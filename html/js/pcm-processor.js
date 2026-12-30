class PCMProcessor extends AudioWorkletProcessor {
  constructor(options) {
    super();

    const opts = options?.processorOptions || {};
    const sr = typeof sampleRate === "number" ? sampleRate : 44100;

    this.chunkSize = opts.chunkSize || 512;
    this.prebufferChunks = opts.prebufferChunks || 4;
    this.maxBufferChunks = Math.max(
      this.prebufferChunks + 2,
      opts.maxBufferChunks || 8,
    );

    // Capture buffer (mono input)
    this.captureBuffer = new Float32Array(this.chunkSize); // change later
    this.captureOffset = 0;

    // Mic de-click: initial mute and micro fade-in
    const micWarmupMs = opts.micWarmupMs ?? 60;
    const micFadeInMs = opts.micFadeInMs ?? 30;
    this.micWarmupRemaining = Math.round((sr * micWarmupMs) / 1000);
    const micFadeFrames = Math.max(1, Math.round((sr * micFadeInMs) / 1000));
    this.micFadeStep = 1.0 / micFadeFrames;
    this.micFadeGain = 0.0;
    this.micReady = this.micWarmupRemaining === 0 && micFadeInMs === 0;

    // Stereo ring buffer (jitter absorption)
    this.prebufferFrames = this.chunkSize * this.prebufferChunks;
    this.maxBufferFrames = this.chunkSize * this.maxBufferChunks;
    this.ringCapacity = this.maxBufferFrames + this.chunkSize * 2;
    this.ringL = new Float32Array(this.ringCapacity);
    this.ringR = new Float32Array(this.ringCapacity);
    this.writeIndex = 0;
    this.readIndex = 0;
    this.availableFrames = 0;

    // Playback de-click state
    this.isPriming = true;
    this.isInitialStart = true;
    this.startupFadeFrames = Math.max(1, Math.round((sr * 40) / 1000));
    this.recoverFadeFrames = 128; // ~2.9 ms @ 44.1 kHz
    this.underrunDecay = 0.985;
    this.fadeGain = 0.0;
    this.fadeStep = 0.0;
    this.lastL = 0.0;
    this.lastR = 0.0;

    // Short linear blend when trimming excess latency
    this.blendStartL = 0.0;
    this.blendStartR = 0.0;
    this.blendTotal = 64;
    this.blendRemaining = 0;

    // Optional telemetry (reported every ~1 s when debugStats is true)
    this.debugStats = Boolean(opts.debugStats);
    this.underrunCount = 0;
    this.overflowCount = 0;
    this.statsIntervalFrames = Math.round(sr);
    this.statsFrameCounter = 0;

    this.port.onmessage = (event) => {
      const interleaved = event.data;
      if (!interleaved || interleaved.length < 2) return;

      const frames = interleaved.length >> 1;
      let trimmed = false;

      // Ensure incoming frames never overwrite unread samples
      const freeSpace = this.ringCapacity - this.availableFrames;
      if (frames > freeSpace) {
        const drop = frames - freeSpace;
        this.readIndex = (this.readIndex + drop) % this.ringCapacity;
        this.availableFrames -= drop;
        trimmed = true;
      }

      let w = this.writeIndex;
      const cap = this.ringCapacity;
      for (let i = 0; i < frames; i++) {
        const idx = i * 2;
        this.ringL[w] = interleaved[idx];
        this.ringR[w] = interleaved[idx + 1];
        w++;
        if (w === cap) w = 0;
      }
      this.writeIndex = w;
      this.availableFrames += frames;

      // Keep worst-case latency bounded with a smooth blend instead of a hard drop
      if (this.availableFrames > this.maxBufferFrames) {
        const excess = this.availableFrames - this.prebufferFrames;
        this.readIndex = (this.readIndex + excess) % this.ringCapacity;
        this.availableFrames -= excess;
        trimmed = true;
      }

      if (trimmed) {
        this.overflowCount++;
        this.startDeclickBlend();
      }
    };
  }

  startDeclickBlend() {
    if (!this.isPriming) {
      this.blendStartL = this.lastL;
      this.blendStartR = this.lastR;
      this.blendRemaining = this.blendTotal;
    }
  }

  decayToSilence() {
    this.lastL *= this.underrunDecay;
    this.lastR *= this.underrunDecay;
    if (Math.abs(this.lastL) < 1e-6) this.lastL = 0.0;
    if (Math.abs(this.lastR) < 1e-6) this.lastR = 0.0;
  }

  process(inputs, outputs) {
    const input = inputs[0]?.[0];
    const outputL = outputs[0]?.[0];
    const outputR = outputs[0]?.[1];

    // 1. Capture microphone audio
    if (input) {
      let offset = 0;

      while (offset < input.length) {
        const remaining = this.chunkSize - this.captureOffset;
        const count = Math.min(remaining, input.length - offset);

        if (this.micReady) {
          this.captureBuffer.set(
            input.subarray(offset, offset + count),
            this.captureOffset,
          );
        } else {
          for (let i = 0; i < count; i++) {
            let sample = 0.0;
            if (this.micWarmupRemaining > 0) {
              this.micWarmupRemaining--;
            } else {
              this.micFadeGain = Math.min(
                1.0,
                this.micFadeGain + this.micFadeStep,
              );
              sample = input[offset + i] * this.micFadeGain;
              if (this.micFadeGain >= 1.0) {
                this.micReady = true;
              }
            }
            this.captureBuffer[this.captureOffset + i] = sample;
          }
        }

        this.captureOffset += count;
        offset += count;

        if (this.captureOffset === this.chunkSize) {
          const chunk = this.captureBuffer;
          this.captureBuffer = new Float32Array(this.chunkSize);
          this.captureOffset = 0;
          this.port.postMessage(chunk, [chunk.buffer]);
        }
      }
    }

    // 2. Play processed stereo audio from ring buffer
    if (outputL) {
      const frames = outputL.length;

      if (this.isPriming && this.availableFrames >= this.prebufferFrames) {
        this.isPriming = false;
        this.fadeGain = 0.0;
        const fadeFrames = this.isInitialStart
          ? this.startupFadeFrames
          : this.recoverFadeFrames;
        this.fadeStep = 1.0 / fadeFrames;
        this.isInitialStart = false;
      }

      if (this.isPriming) {
        for (let i = 0; i < frames; i++) {
          this.decayToSilence();
          outputL[i] = this.lastL;
          if (outputR) outputR[i] = this.lastR;
        }
      } else {
        let r = this.readIndex;
        const cap = this.ringCapacity;

        for (let i = 0; i < frames; i++) {
          if (this.availableFrames > 0) {
            let sampleL = this.ringL[r];
            let sampleR = this.ringR[r];
            r++;
            if (r === cap) r = 0;
            this.availableFrames--;

            if (this.blendRemaining > 0) {
              const t =
                (this.blendTotal - this.blendRemaining + 1) / this.blendTotal;
              sampleL = this.blendStartL + (sampleL - this.blendStartL) * t;
              sampleR = this.blendStartR + (sampleR - this.blendStartR) * t;
              this.blendRemaining--;
            }

            if (this.fadeGain < 1.0) {
              this.fadeGain = Math.min(1.0, this.fadeGain + this.fadeStep);
              sampleL *= this.fadeGain;
              sampleR *= this.fadeGain;
            }

            this.lastL = sampleL;
            this.lastR = sampleR;
            outputL[i] = sampleL;
            if (outputR) outputR[i] = sampleR;
          } else {
            // Underrun: count once per event and re-prime
            if (!this.isPriming) {
              this.underrunCount++;
            }
            this.isPriming = true;
            this.blendRemaining = 0;
            this.decayToSilence();
            outputL[i] = this.lastL;
            if (outputR) outputR[i] = this.lastR;
          }
        }

        this.readIndex = r;
      }

      if (this.debugStats) {
        this.statsFrameCounter += frames;
        if (this.statsFrameCounter >= this.statsIntervalFrames) {
          this.statsFrameCounter = 0;
          this.port.postMessage({
            type: "stats",
            underruns: this.underrunCount,
            overflows: this.overflowCount,
            bufferedFrames: this.availableFrames,
          });
        }
      }
    }

    return true;
  }
}

registerProcessor("pcm-processor", PCMProcessor);