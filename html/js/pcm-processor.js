class PCMProcessor extends AudioWorkletProcessor {
  constructor() {
    super();

    this.chunkSize = 256; // mono input
    this.captureBuffer = new Float32Array(this.chunkSize);
    this.captureOffset = 0;

    this.playbackQueue = [];
    this.currentChunk = null;
    this.playbackFrameOffset = 0;

    this.port.onmessage = (event) => {
      this.playbackQueue.push(event.data);
    };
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

        this.captureBuffer.set(
          input.subarray(offset, offset + count),
          this.captureOffset
        );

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

    // 2. Play processed interleaved audio received from Python
    if (outputL) {
      const frames = outputL.length;
      let outFrame = 0;

      while (outFrame < frames) {
        if (!this.currentChunk) {
          this.currentChunk = this.playbackQueue.shift() || null;
          this.playbackFrameOffset = 0;
        }

        if (!this.currentChunk) {
          break;
        }

        const totalFrames = this.currentChunk.length >> 1
        const remaining = totalFrames - this.playbackFrameOffset;
        const count = Math.min(remaining, frames - outFrame);

        for (let i = 0; i < count; i++) {
          const idx = (this.playbackFrameOffset + i) *2;
          outputL[outFrame + i] = this.currentChunk[idx];
          if (outputR) {
            outputR[outFrame + i] = this.currentChunk[idx+1]
          }
        }

        outFrame += count;
        this.playbackFrameOffset += count;

        if (this.playbackFrameOffset >= totalFrames) {
          this.currentChunk = null;
        }
      }
    }

    return true;
  }
}

registerProcessor("pcm-processor", PCMProcessor);