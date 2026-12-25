import {
  FilesetResolver,
  GestureRecognizer,
  HandLandmarker,
} from "https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@latest/vision_bundle.mjs";
import { handleStartRecording, handleStopRecording } from "./main.js";
import { EFFECT_ENUMS } from "./constants.js";
import { checkCamera, checkMicrophone } from "./utilities.js";

let pythonReady = false;
let mediaReady = false;
const isReady = () => pythonReady && mediaReady;
let guideShown = false;

// hold the MediaStream for webcam
let stream;
let animationId;
let isRunning = false;

const elemSetup = document.getElementById("setup");
const elemPythonReady = document.getElementById("pythonReady");
const elemAllowCamera = document.getElementById("allowCamera");
const elemAllowMicrophone = document.getElementById("allowMicrophone");
const elemControlGuide = document.getElementById("controlGuide");

const btnStart = document.getElementById("btnStart");
btnStart.disabled = true;

const btnStop = document.getElementById("btnStop");
const btnCamera = document.getElementById("btnCamera");
const btnMic = document.getElementById("btnMic");
const btnGuide = document.getElementById("btnGuide");

// python is ready
window.addEventListener("pythonready", async (event) => {
  console.log("Python ready");
  elemPythonReady.innerHTML = "Python ready? Success";
  pythonReady = true;

  const cameraReady = await checkCamera();
  if (!cameraReady) {
    elemAllowCamera.innerHTML = "Camera allowed? Failed";
    return;
  }

  elemAllowCamera.innerHTML = "Camera allowed? Success";
  const microphoneReady = await checkMicrophone();
  if (!microphoneReady) {
    elemAllowMicrophone.innerHTML = "Microphone allowed? Failed";
    return;
  }

  elemAllowMicrophone.innerHTML = "Microphone allowed? Success";
  mediaReady = cameraReady && microphoneReady;
  btnStart.disabled = false;
});

// ----- Region: Gesture detection

// DOM
const video = document.getElementById("webcam");
const canvas = document.getElementById("overlay");
const ctx = canvas.getContext("2d");

const statusEl = document.getElementById("status");
const filterEl = document.getElementById("filter");
const gestureEl = document.getElementById("gesture");
const intensityEl = document.getElementById("intensity");

// MediaPipe
let recognizer;

// Gesture -> filter mapping
const FILTER_MAP = {
  Open_Palm: EFFECT_ENUMS.angelic,
  Closed_Fist: EFFECT_ENUMS.demonic,
  Victory: EFFECT_ENUMS.robotic,
  Pointing_Up: EFFECT_ENUMS.underwater,
  Thumb_Up: EFFECT_ENUMS.vintage,
};

// Hand connections for drawing
const CONNECTIONS = [
  [0, 1],
  [1, 2],
  [2, 3],
  [3, 4],
  [0, 5],
  [5, 6],
  [6, 7],
  [7, 8],
  [5, 9],
  [9, 10],
  [10, 11],
  [11, 12],
  [9, 13],
  [13, 14],
  [14, 15],
  [15, 16],
  [13, 17],
  [17, 18],
  [18, 19],
  [19, 20],
  [0, 17],
];

// Clamp value
function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

// Smooth parameter changes
function smooth(current, target, amount = 0.2) {
  return current + (target - current) * amount;
}

// Calculate distance between thumb and index finger
function getPinchDistance(landmarks) {
  const thumb = landmarks[4];
  const index = landmarks[8];

  const dx = thumb.x - index.x;
  const dy = thumb.y - index.y;

  return Math.sqrt(dx * dx + dy * dy);
}

// Convert pinch distance into intensity
function calculateIntensity(landmarks) {
  const distance = getPinchDistance(landmarks);

  // Closed pinch = 0
  // Open fingers = 1
  return clamp((distance - 0.025) / (0.2 - 0.025), 0, 1);
}

// Update application state and UI
function updateController() {
  // state.cutoff = calculateCutoff(state.intensity);

  filterEl.textContent = window._state.filter;
  gestureEl.textContent = window._state.gesture;

  intensityEl.textContent = `${Math.round(window._state.intensity * 100)}%`;

  // cutoffEl.textContent = `Cutoff: ${Math.round(state.cutoff)} Hz`;

  // Send commands to the audio engine
  // window.dispatchEvent(
  //   new CustomEvent("gesturefilterchange", {
  //     detail: {
  //       filter: window._state.filter,
  //       intensity: window._state.intensity,
  //       // cutoff: state.cutoff,
  //     },
  //   }),
  // );
}

// Draw hand landmarks
function drawHands(landmarksArray) {
  ctx.clearRect(0, 0, canvas.width, canvas.height);

  for (const landmarks of landmarksArray) {
    const points = landmarks.map((point) => ({
      x: point.x * canvas.width,
      y: point.y * canvas.height,
    }));

    ctx.strokeStyle = "#00e5a0";
    ctx.lineWidth = 3;

    for (const [a, b] of CONNECTIONS) {
      ctx.beginPath();
      ctx.moveTo(points[a].x, points[a].y);
      ctx.lineTo(points[b].x, points[b].y);
      ctx.stroke();
    }

    ctx.fillStyle = "#ffffff";

    for (const point of points) {
      ctx.beginPath();
      ctx.arc(point.x, point.y, 4, 0, Math.PI * 2);
      ctx.fill();
    }
  }
}

// Initialize MediaPipe
async function initialize() {
  statusEl.textContent = "Loading MediaPipe...";

  const vision = await FilesetResolver.forVisionTasks(
    "https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@latest/wasm",
  );

  recognizer = await GestureRecognizer.createFromOptions(vision, {
    baseOptions: {
      modelAssetPath:
        "https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/1/gesture_recognizer.task",
      delegate: "GPU",
    },

    runningMode: "VIDEO",
    numHands: 2,

    minHandDetectionConfidence: 0.6,
    minHandPresenceConfidence: 0.6,
    minTrackingConfidence: 0.6,
  });

  statusEl.textContent = "Ready";
}

// Start webcam
async function startCamera() {
  try {
    await initialize();

    stream = await navigator.mediaDevices.getUserMedia({
      video: {
        facingMode: "user",
        width: { ideal: 1280 },
        height: { ideal: 720 },
      },
      audio: false,
    });

    video.srcObject = stream;
    await video.play();

    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;

    statusEl.textContent = "Camera running";

    isRunning = true;

    requestAnimationFrame(processFrame);
  } catch (error) {
    console.error(error);
    statusEl.textContent = `Error: ${error.message}`;
  }
}

// Process webcam frames
let lastVideoTime = -1;
let lastUpdateTime = 0;

function processFrame() {
  if (!isRunning) return;

  if (video.readyState >= 2 && video.currentTime !== lastVideoTime) {
    lastVideoTime = video.currentTime;

    const result = recognizer.recognizeForVideo(video, performance.now());

    processHands(result);
  }

  animationId = requestAnimationFrame(processFrame);
}

// Process each detected hand
function processHands(result) {
  const hands = result.landmarks || [];

  // Draw both hands
  drawHands(hands);

  // Support both naming conventions across API versions
  const handednessGroups = result.handednesses ?? result.handedness ?? [];

  let rightHandIndex = -1;
  let leftHandIndex = -1;

  // Identify hands by MediaPipe handedness
  handednessGroups.forEach((group, index) => {
    const side = group?.[0]?.categoryName;

    if (side === "Right") rightHandIndex = index;
    if (side === "Left") leftHandIndex = index;
  });

  // RIGHT HAND: Select filter
  if (rightHandIndex !== -1) {
    const gestureGroup = result.gestures?.[rightHandIndex];
    const topGesture = gestureGroup?.[0];

    if (topGesture && topGesture.score >= 0.65) {
      const gesture = topGesture.categoryName;

      const selectedFilter = FILTER_MAP[gesture];

      if (selectedFilter !== undefined) {
        window._state.filter = selectedFilter;
        window._state.gesture = gesture;
      }
    }
  }

  // LEFT HAND: Control filter intensity
  if (leftHandIndex !== -1) {
    const leftLandmarks = hands[leftHandIndex];

    const targetIntensity = calculateIntensity(leftLandmarks);

    window._state.intensity = smooth(
      window._state.intensity,
      targetIntensity,
      0.2,
    );
  }

  // Limit UI/audio updates to approximately 30 Hz
  const now = performance.now();

  if (now - lastUpdateTime >= 33) {
    lastUpdateTime = now;
    updateController();
  }
}

function stopCamera() {
  if (animationId !== null) {
    cancelAnimationFrame(animationId);
    animationId = null;
  }

  if (stream) {
    // Stop all tracks (video/audio)
    stream.getTracks().forEach((track) => track.stop());
    stream = null;
  } else {
    console.log("Camera is not running");
  }

  video.pause();
  video.srcObject = null;
}

btnStart.addEventListener("click", async () => {
  elemSetup.style.display = "none";
  window._state.mic = true;
  window._state.camera = true;
  await handleStartRecording();
  await startCamera();
});

btnStop.addEventListener("click", async () => {
  isRunning = false;
  window._state.mic = false;
  window._state.camera = false;

  elemSetup.style.display = "flex";
  handleStopRecording();
  stopCamera();
});

btnMic.addEventListener("click", async () => {
  if (window._state.mic) {
    // turn off mic
    btnMic.innerHTML = '<i data-lucide="mic-off"></i>';
    lucide.createIcons({
      root: btnMic,
    });
    handleStopRecording();
  } else {
    // turn on mic
    btnMic.innerHTML = '<i data-lucide="mic"></i>';
    lucide.createIcons({
      root: btnMic,
    });
    await handleStartRecording();
  }

  window._state.mic = !window._state.mic;
});

btnCamera.addEventListener("click", async () => {
  if (window._state.camera) {
    // turn off camera
    btnCamera.innerHTML = '<i data-lucide="video-off"></i>';
    lucide.createIcons({
      root: btnCamera,
    });
    stopCamera();
  } else {
    // turn on camera
    btnCamera.innerHTML = '<i data-lucide="video"></i>';
    lucide.createIcons({
      root: btnCamera,
    });
    await startCamera();
  }

  window._state.camera = !window._state.camera;
});

btnGuide.addEventListener("click", () => {
  elemControlGuide.style.display = guideShown ? "none" : "block";
  btnGuide.innerHTML = guideShown ? "Show guide" : "Hide guide";
  guideShown = !guideShown;
});
