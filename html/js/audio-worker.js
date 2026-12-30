import { loadPyodide } from "https://cdn.jsdelivr.net/pyodide/v314.0.6/full/pyodide.mjs";

let py = null;
let pyProcessAudio = null;
let pySetEffect = null;
let pyResetAudio = null;

let workletPort = null;
let sampleRate = 44100;
let activeEffect = "none";
let currentMix = 0.0;

// Output buffer pool (Float32Array of 2*chunkSize) recycled from worklet
const outputPool = [];
const MAX_POOL_SIZE = 8;

let lastErrorLogTime = 0;

async function fetchText(url) {
    const res = await fetch(url);
    if (!res.ok) {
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

async function initEngine(baseUrl, moduleNames) {
    const [pythonMain, audioModules, pyodide] = await Promise.all([
        fetchText(`${baseUrl}main.txt`),
        Promise.all(
            moduleNames.map(async (name) => ({
            name,
            code: await fetchText(`${baseUrl}audio/${name}.txt`),
            })),
        ),
        loadPyodide(),
    ]);

    py = pyodide;
    await py.loadPackage("numpy");
    mountAudioPackage(py, audioModules);

    await py.runPythonAsync("import importlib; importlib.invalidate_caches()");
    await py.runPythonAsync(pythonMain);

    pyProcessAudio = py.globals.get("process_audio");
    pySetEffect = py.globals.get("set_effect");
    pyResetAudio = py.globals.get("reset_audio");

    self.postMessage({ type: "ready" });
}

function takeOutputBuffer(length) {
    while (outputPool.length > 0) {
        const candidate = outputPool.pop();
        if (candidate instanceof Float32Array && candidate.length === length) {
            return candidate;
        }
    }
    return new Float32Array(length);
}

function copyResultToBuffer(result, expectedLength) {
    // Direct reading of WASM buffer of Pyodide to a recyled Float32Array
    if (typeof result.getBuffer === "function") {
        let pyBuf = null;
        try {
            pyBuf = result.getBuffer("f32");
            const view = pyBuf.data;
            if (view) {
            if (view.length === 0) return null;
            const outBuf = takeOutputBuffer(view.length);
            outBuf.set(view);
            return outBuf;
            }
        } finally {
            pyBuf?.release();
        }
    }

    // Fallback when getBuffer is not available
    const output = result.toJs();
    const len = output.length || expectedLength;
    if (len === 0) return null;
    const outBuf = takeOutputBuffer(len);
    outBuf.set(output);
    return outBuf;
}

function handleAudioChunk(event) {
    if (!workletPort || !pyProcessAudio) return;

    const msg = event.data;
    if (!msg || msg.type !== "audio" || !(msg.input instanceof Float32Array)) {
        return;
    }

    const inputArray = msg.input;
    const recycledOutput = msg.recycle;

    // Store output buffer to recycle it
    if (
        recycledOutput instanceof Float32Array &&
        recycledOutput.length === inputArray.length * 2 &&
        outputPool.length < MAX_POOL_SIZE
    ) {
        outputPool.push(recycledOutput);
    }

    let pyInput = null;
    let result = null;
    let outBuf = null;

    try {
        pyInput = py.toPy(inputArray);
        result = pyProcessAudio(pyInput, sampleRate, currentMix);
        outBuf = copyResultToBuffer(result, inputArray.length * 2);
    } catch (error) {
        const now = performance.now();
        if (now - lastErrorLogTime > 1000) {
        lastErrorLogTime = now;
        console.error("[AudioWorker] Error en process_audio:", error);
        }
    } finally {
        // Free proxies before sending inputArray.buffer back
        pyInput?.destroy();
        result?.destroy();
    }

    if (outBuf && outBuf.length > 0) {
        workletPort.postMessage(
        { type: "audio", output: outBuf, recycle: inputArray },
        [outBuf.buffer, inputArray.buffer],
        );
    } else {
        workletPort.postMessage(
        { type: "recycle", buffer: inputArray },
        [inputArray.buffer],
        );
    }
}

function stopStream() {
    if (workletPort) {
        workletPort.onmessage = null;
        workletPort.close();
        workletPort = null;
    }

    outputPool.length = 0;
    pyResetAudio?.();
}

function startStream(msg) {
    stopStream();

    workletPort = msg.port;
    sampleRate = Number(msg.sampleRate) || 44100;
    activeEffect = String(msg.filter || "none").toLowerCase();
    const nextMix = Number(msg.intensity);
    currentMix = Number.isFinite(nextMix) ? nextMix : 0.0;

    pyResetAudio?.(sampleRate);
    pySetEffect?.(activeEffect);

    workletPort.onmessage = handleAudioChunk;
}

self.onmessage = async (event) => {
    const msg = event.data;
    if (!msg || !msg.type) return;

    switch (msg.type) {
        case "init": {
        try {
            await initEngine(msg.baseUrl, msg.modules);
        } catch (error) {
            self.postMessage({
            type: "error",
            message: error?.message || String(error),
            });
        }
        break;
        }

        case "start": {
        startStream(msg);
        break;
        }

        case "params": {
        if (msg.filter !== undefined) {
            const nextFilter = String(msg.filter || "none").toLowerCase();
            if (nextFilter !== activeEffect) {
            activeEffect = nextFilter;
            if (workletPort && pySetEffect) {
                pySetEffect(activeEffect);
            }
            }
        }
        if (msg.intensity !== undefined) {
            const nextMix = Number(msg.intensity);
            if (Number.isFinite(nextMix)) {
            currentMix = nextMix;
            }
        }
        break;
        }

        case "stop": {
        stopStream();
        break;
        }
    }
};