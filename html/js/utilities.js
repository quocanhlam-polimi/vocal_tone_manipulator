export async function checkCamera() {
  if ("getUserMedia" in navigator.mediaDevices) {
    try {
      await navigator.mediaDevices.getUserMedia({ video: true });
      return true;
    } catch (e) {
      // Camera access denied or unavailable
      console.error("Error accessing camera:", error);
      return false;
    }
  } else {
    alert("Camera API not supported in this browser.");
    return false;
  }
}

export async function checkMicrophone() {
  if ("getUserMedia" in navigator.mediaDevices) {
    try {
      await navigator.mediaDevices.getUserMedia({ audio: true });
      return true;
    } catch (e) {
      // Microphone access denied or unavailable
      console.error("Error accessing microphone:", error);
      return false;
    }
  } else {
    alert("Audio API not supported in this browser.");
    return false;
  }
}
