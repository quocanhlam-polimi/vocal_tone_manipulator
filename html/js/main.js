import { loadPyodide } from "https://cdn.jsdelivr.net/pyodide/v314.0.6/full/pyodide.mjs";

let py = null;

// Cache references to python functions
let pyProcessAudio = null;
let pySetEffect = null;
let pyResetAudio = null;
let lastActiveEffect = null;
let sessionId = 0;  // Session is when you turn on or off the mic

// Audio engine config
const AUDIO_CONFIG = {
  chunkSize: 512,       // 256 (~5.8 ms) or 512 (~11.6 ms) @ 44.1 kHz
  prebufferChunks: 4,   // ~46 ms jitter cushion before playback starts
  maxBufferChunks: 8,   // ~93 ms ceiling before smooth trim
  micWarmupMs: 60,      // Mutes initial hardware mic-on pop
  micFadeInMs: 30,      // Smooth ramp-in on mic activation
  debugStats: true,    // True to show underruns/overflows every ~1 s
};

// Used audio functions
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

async function fetchText(url) {
  const res = await fetch(url);
  if (!res.ok){
    throw new Error(`Fail to load ${url}: ${res.status} ${res.statusText}`);
  }
  return res.text();
}

function mountAudioPackage(pyodide, modules) {
  pyodide.FS.mkdirTree("audio");

  for (const { name, code } of modules) {
    pyodide.FS.writeFile(`audio/${name}.py`, code, { encoding: "utf8" });
  }
}

setTimeout(async () => {
  try {
    const [pythonMain, audioModules, pyodide] = await Promise.all([
      fetchText("./main.txt"),
      Promise.all(
        AUDIO_MODULES.map(async (name) => ({
          name,
          code: await fetchText(`./audio/${name}.txt`),
        })),
      ),
      loadPyodide(),
    ]);

    py = pyodide;
    await py.loadPackage("numpy");
    mountAudioPackage(py, audioModules);

    await py.runPythonAsync("import importlib; importlib.invalidate_caches()");
    await py.runPythonAsync(pythonMain);

    // Save calls on cache on init
    pyProcessAudio = py.globals.get("process_audio");
    pySetEffect = py.globals.get("set_effect");
    pyResetAudio = py.globals.get("reset_audio");

    window.dispatchEvent(new CustomEvent("pythonready"));
  } catch (error) {
    console.error("Error initializing Pyodide and audio modules:", error);
  }
});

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

export async function handleStartRecording() {
  if (!py || !pyProcessAudio || !pySetEffect || !pyResetAudio) {
    console.warn("Python: Loading audio engine...");
    return;
  }

  // Stops previous session or new pending session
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

    // 4. Synchronize AudioContext with Python's initial state
    const sampleRate = audioContext.sampleRate;
    pyResetAudio(sampleRate);
    const initialEffect = (window._state?.filter || "none").toLowerCase();
    pySetEffect(initialEffect);
    lastActiveEffect = initialEffect;

    // 5. Connect microphone to AudioWorklet
    const source = audioContext.createMediaStreamSource(stream);
    window._processor.source = source;

    source.connect(worklet);
    worklet.connect(audioContext.destination);

    // 6. Send captured audio to Python
    worklet.port.onmessage = (event) => {
      if (mySession !== sessionId) return;

      const data = event.data;
      if (!(data instanceof Float32Array)) {
        if (data?.type === "stats") {
          console.log(
            `[AudioWorklet] underruns=${data.underruns} overflows=${data.overflows} buffered=${data.bufferedFrames}`,
          );
        }
        return;
      }

      const activeEffect = (window._state?.filter || "none").toLowerCase();
      const mixEffect = Number(window._state?.intensity ?? 0);

      if (activeEffect !== lastActiveEffect) {
        pySetEffect(activeEffect);
        lastActiveEffect = activeEffect;
      }

      const input = py.toPy(data);
      let result = null;
      let outputBuffer = null;

      try {
        result = pyProcessAudio(input, sampleRate, mixEffect);
        const output = result.toJs();

        outputBuffer =
          output instanceof Float32Array &&
          output.byteOffset === 0 &&
          output.byteLength === output.buffer.byteLength
            ? output
            : new Float32Array(output);
      } finally {
        input.destroy();
        result?.destroy();
      }

      if (outputBuffer && outputBuffer.length > 0) {
        worklet.port.postMessage(outputBuffer, [outputBuffer.buffer]);
      }
    };
  } catch (error) {
    console.error(error);

    stream?.getTracks().forEach((track) => track.stop());
    audioContext?.close();
    handleStopRecording();
  }
}

export function handleStopRecording() {
  sessionId++;

  if (window._processor.worklet) {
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

  lastActiveEffect = null;
  pyResetAudio?.();
}
