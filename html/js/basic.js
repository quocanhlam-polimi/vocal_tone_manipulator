const elemEffectsContaniner = document.getElementById("effectsContainer");

const btnStart = document.getElementById("btnStart");
const btnStop = document.getElementById("btnStop");

console.log('11111111')

btnStart.disabled = true;
btnStop.disabled = true;

btnStart.addEventListener("click", handleStartRecording);
btnStop.addEventListener("click", handleStopRecording);

// python is ready
window.addEventListener("pythonready", (event) => {
  btnStart.disabled = false;
  btnStop.disabled = false;
});

// Model

// View
// Init effects
EFFECTS.forEach((effect) => {
  const effectElem = document.createElement("div");
  effectElem.classList.add("effect-item");
  effectElem.id = "effectItem_" + effect.key;
  effectElem.innerHTML = `
    <div class="effect-item__title">${effect.name}</div>
  `;

  effectElem.addEventListener("click", () => {
    // TODO: handle update effect configuration panel here
    console.log("select", effect.name);
  });

  elemEffectsContaniner.appendChild(effectElem);
});
