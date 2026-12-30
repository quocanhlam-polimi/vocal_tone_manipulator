let audioWorker = null;
let workerReady = false;
let sessionId = 0;  // Session is when the mic is turned on

// Parameter sync to worker
let paramSyncTimer = null;
let lastSentFilter = null;
let lastSentIntensity = null;

// Audio engine config
const AUDIO_CONFIG = {
  // Latency: chunkSize/sampleRate
  chunkSize: 256,       // 256: 5.8ms / 512: 11.6 ms (@44.1 kHz)
  prebufferChunks: 2,   // each +5.8ms latency @ 44.1 kHz
  maxBufferChunks: 5,   // max latency to avoid clicks
  micWarmupMs: 60,      // [ms] initial mute
  micFadeInMs: 30,      // [ms] fade in when turning on mic
  debugStats: true,    // set true to print underruns/overflows on console every 1s
};

// python modules inside /audio
const AUDIO_MODULES = [
  "__init__",
  "base",
  "pre_fx",
  "post_fx",
  "fx_angelic",
  "fx_demonic",
  "fx_robotic",
  "fx_underwater",
  "fx_vintage",
];

function initAudioWorker() {
  audioWorker = new Worker(new URL("./audio-worker.js", import.meta.url), {
    type: "module",
  });

  audioWorker.onmessage = (event) => {
    const msg = event.data;
    if (!msg || !msg.type) return;

    if (msg.type === "ready") {
      workerReady = true;
      window.dispatchEvent(new CustomEvent("pythonready"));
    } else if (msg.type === "error") {
      console.error("Error initializing Pyodide worker:", msg.message);
    }
  };

  audioWorker.onerror = (event) => {
    console.error("Audio worker runtime error:", event.message);
  };

  const baseUrl = new URL("./", document.baseURI).href;
  audioWorker.postMessage({
    type: "init",
    baseUrl,
    modules: AUDIO_MODULES,
  });
}

initAudioWorker();

window._processor = {
  stream: null,
  audioContext: null,
  worklet: null,
  source: null,
  ws: null,
};

// Current controller state
window._state = {
  filter: "none",
  gesture: "none",
  intensity: 0,
  mic: false,
  camera: false,
};

function syncParams() {
  if (!audioWorker) return;

  const filter = (window._state?.filter || "none").toLowerCase();
  const rawIntensity = Number(window._state?.intensity ?? 0);
  const intensity = Number.isFinite(rawIntensity) ? rawIntensity : 0;

  const filterChanged = filter !== lastSentFilter;
  const intensityChanged =
    lastSentIntensity === null || Math.abs(intensity - lastSentIntensity) > 1e-4;

  if (filterChanged || intensityChanged) {
    lastSentFilter = filter;
    lastSentIntensity = intensity;
    audioWorker.postMessage({ type: "params", filter, intensity });
  }
}

export async function handleStartRecording() {
  if (!audioWorker || !workerReady) {
    console.warn("Python worker: Loading audio engine...");
    return;
  }

  handleStopRecording();
  const mySession = ++sessionId;

  let stream = null;
  let audioContext = null;

  try {
    // 1. Request microphone access
    stream = await navigator.mediaDevices.getUserMedia({
      audio: {
        channelCount: 1,
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      },
    });

    if (mySession !== sessionId) {
      stream.getTracks().forEach((track) => track.stop());
      return;
    }

    // 2. Create audio context
    audioContext = new AudioContext({ latencyHint: "interactive" });
    if (audioContext.state === "suspended") {
      await audioContext.resume();
    }

    if (mySession !== sessionId) {
      stream.getTracks().forEach((track) => track.stop());
      audioContext.close();
      return;
    }

    await audioContext.audioWorklet.addModule("./js/pcm-processor.js");

    if (mySession !== sessionId) {
      stream.getTracks().forEach((track) => track.stop());
      audioContext.close();
      return;
    }

    window._processor.stream = stream;
    window._processor.audioContext = audioContext;

    // 3. Create AudioWorklet (mono input, stereo output)
    const worklet = new AudioWorkletNode(audioContext, "pcm-processor", {
      numberOfInputs: 1,
      numberOfOutputs: 1,
      outputChannelCount: [2],
      processorOptions: AUDIO_CONFIG,
    });

    window._processor.worklet = worklet;

    // Optional metrics sent from worker
    worklet.port.onmessage = (event) => {
      const data = event.data;
      if (data?.type === "stats") {
        console.log(
          `[AudioWorklet] underruns=${data.underruns} overflows=${data.overflows} buffered=${data.bufferedFrames}`,
        );
      }
    };

    // 4. AudioWorklet <-> Web Worker direct connection (MessageChannel)
    const sampleRate = audioContext.sampleRate;
    const initialFilter = (window._state?.filter || "none").toLowerCase();
    const rawIntensity = Number(window._state?.intensity ?? 0);
    const initialIntensity = Number.isFinite(rawIntensity) ? rawIntensity : 0;

    const channel = new MessageChannel();
    audioWorker.postMessage(
      {
        type: "start",
        port: channel.port1,
        sampleRate,
        filter: initialFilter,
        intensity: initialIntensity,
      },
      [channel.port1],
    );
    worklet.port.postMessage({ type: "connect", port: channel.port2 }, [
      channel.port2,
    ]);

    lastSentFilter = initialFilter;
    lastSentIntensity = initialIntensity;

    // 5. Connect microphone to AudioWorklet
    const source = audioContext.createMediaStreamSource(stream);
    window._processor.source = source;

    source.connect(worklet);
    worklet.connect(audioContext.destination);

    // 6. Checks window._state changes while session is active
    paramSyncTimer = setInterval(syncParams, 16);
  } catch (error) {
    console.error(error);

    stream?.getTracks().forEach((track) => track.stop());
    audioContext?.close();
    handleStopRecording();
  }
}

export function handleStopRecording() {
  sessionId++;

  if (paramSyncTimer !== null) {
    clearInterval(paramSyncTimer);
    paramSyncTimer = null;
  }

  audioWorker?.postMessage({ type: "stop" });

  if (window._processor.worklet) {
    window._processor.worklet.port.postMessage({ type: "disconnect" });
    window._processor.worklet.port.onmessage = null;
  }

  window._processor.ws?.close();
  window._processor.ws = null;

  window._processor.source?.disconnect();
  window._processor.worklet?.disconnect();

  window._processor.stream?.getTracks().forEach((track) => track.stop());

  window._processor.audioContext?.close();

  window._processor.source = null;
  window._processor.worklet = null;
  window._processor.stream = null;
  window._processor.audioContext = null;

  lastSentFilter = null;
  lastSentIntensity = null;
}