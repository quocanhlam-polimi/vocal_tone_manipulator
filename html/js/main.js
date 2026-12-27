import { loadPyodide } from "https://cdn.jsdelivr.net/pyodide/v314.0.6/full/pyodide.mjs";

let py;

setTimeout(async () => {
  const PYTHON = await fetch("./main.txt").then((res) => res.text());

  py = await loadPyodide();
  // load python package
  await py.loadPackage("numpy");
  await py.runPythonAsync(PYTHON);

  window.dispatchEvent(new CustomEvent("pythonready"));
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
  try {
    // 1. Request microphone access
    const stream = await navigator.mediaDevices.getUserMedia({
      audio: {
        channelCount: 1,
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      },
    });
    window._processor.stream = stream;

    // 2. Create audio context
    const audioContext = new AudioContext();
    
    audioContext.destination.channelCount = Math.min(2, audioContext.destination.maxChannelCount || 2);
    // audioContext.destination.channelCountMode = "explicit";
    // audioContext.destination.channelInterpretation = "speakers";
    // console.log("SR:", audioContext.sampleRate, "maxCh:", audioContext.destination.maxChannelCount);
    // window._processor.audioContext = audioContext;

    await audioContext.audioWorklet.addModule("./js/pcm-processor.js");

    // 3. Create AudioWorklet (mono input, stereo output)
    const worklet = new AudioWorkletNode(audioContext, "pcm-processor", {
      numberOfInputs: 1,
      numberOfOutputs: 1,
      outputChannelCount: [2],
    });

    window._processor.worklet = worklet;
    const sampleRate = audioContext.sampleRate; // get sample rate

    // 4. Connect microphone to AudioWorklet
    const source = audioContext.createMediaStreamSource(stream);
    window._processor.source = source;

    source.connect(worklet);
    worklet.connect(audioContext.destination);

    // 6. Send captured audio to Python
    worklet.port.onmessage = (event) => {
      const samples = event.data;

      const input = py.toPy(samples);

      // TODO: pass filter and parameters here
      const result = py.globals.get("process_audio")(input, sampleRate);

      const output = result.toJs();

      input.destroy();
      result.destroy();

      const outputBuffer = new Float32Array(output);

      // Transfer processed samples to AudioWorklet
      worklet.port.postMessage(outputBuffer, [outputBuffer.buffer]);
    };
  } catch (error) {
    console.error(error);

    handleStopRecording();
  }
}

export function handleStopRecording() {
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
}
