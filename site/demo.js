// The desktop at the top of the page. It works the way the app does: a dark sheet sits directly beneath the
// active window, and a second sheet lets one fade out while the other fades in, so the background never flashes.
const stage = document.getElementById("stage");
const windows = [...stage.querySelectorAll(".win")];
const toggle = document.getElementById("toggle");
const strength = document.getElementById("strength");
const value = document.getElementById("value");
const lift = document.getElementById("lift");
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const FADE = 250;

let [front, back] = stage.querySelectorAll(".shade");
let frontOpacity = 0, backOpacity = 0;
let on = false, lifted = false, highest = 0, frame = 0;

const total = () => 1 - (1 - frontOpacity) * (1 - backOpacity);

function show() {
  front.style.opacity = frontOpacity;
  back.style.opacity = backOpacity;
}

function fade() {
  const goal = on && !lifted ? strength.value / 100 : 0;
  const startFront = frontOpacity, startTotal = total(), start = performance.now();
  const duration = reduceMotion.matches ? 0 : FADE;
  cancelAnimationFrame(frame);
  const step = (now) => {
    const t = duration ? Math.min(Math.max((now - start) / duration, 0), 1) : 1;
    const eased = t * t * (3 - 2 * t);
    const sum = startTotal + (goal - startTotal) * eased;
    frontOpacity = startFront + (goal - startFront) * eased;
    backOpacity = t === 1 || frontOpacity >= 1 ? 0 : Math.max(1 - (1 - sum) / (1 - frontOpacity), 0);
    show();
    if (t < 1) frame = requestAnimationFrame(step);
  };
  step(start);
}

function activate(win) {
  if (win.classList.contains("active")) return;
  windows.forEach((w) => w.classList.toggle("active", w === win));
  highest += 2;
  win.style.zIndex = highest;
  backOpacity = total();
  frontOpacity = 0;
  [front, back] = [back, front];
  front.style.zIndex = highest - 1;
  show();
  fade();
}

function setOn(next) {
  on = next;
  toggle.textContent = on ? "Turn Dimming Off" : "Turn Dimming On";
  fade();
}

function setLifted(next) {
  if (lifted !== next) { lifted = next; fade(); }
}

for (const win of windows) {
  win.addEventListener("pointerdown", () => activate(win));
  win.querySelector(".bar").addEventListener("click", () => activate(win)); // keyboard
}
toggle.addEventListener("click", () => setOn(!on));
strength.addEventListener("input", () => {
  value.textContent = `${strength.value}%`;
  on ? fade() : setOn(true);
});
lift.addEventListener("pointerdown", (e) => { lift.setPointerCapture(e.pointerId); setLifted(true); });
for (const type of ["pointerup", "pointercancel", "blur"]) lift.addEventListener(type, () => setLifted(false));
lift.addEventListener("keydown", (e) => { if (e.key === " " || e.key === "Enter") { e.preventDefault(); setLifted(true); } });
lift.addEventListener("keyup", () => setLifted(false));

// Start as a normal busy desktop, then switch the app on.
activate(stage.querySelector(".main"));
toggle.textContent = "Turn Dimming On";
setTimeout(() => { if (!on) setOn(true); }, 900);
