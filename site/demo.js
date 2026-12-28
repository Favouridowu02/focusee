// The desktop in the demo. It works the way the app does: a dark sheet sits directly beneath the
// active window, and a second sheet lets one fade out while the other fades in, so the background never flashes.
const stage = document.getElementById("stage");
const windows = [...stage.querySelectorAll(".win")];
const toggle = document.getElementById("toggle");
const strength = document.getElementById("strength");
const value = document.getElementById("value");
const presets = [...document.querySelectorAll("[data-strength]")];
const compare = [...document.querySelectorAll("[data-on][type=button]")];
const title = document.getElementById("title");
const detail = document.getElementById("detail");
const lift = document.getElementById("lift");
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const FADE = 250;

let [front, back] = stage.querySelectorAll(".shade");
let frontOpacity = 0, backOpacity = 0;
let touched = false; // stop the automatic start once someone tries the demo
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

/** The same wording the app uses. */
function describe() {
  const name = stage.querySelector(".active")?.dataset.name;
  const [a, b] = !on ? ["Dimming is off", "All your windows look normal."]
    : lifted ? ["Showing everything", "Let go to dim again."]
    : [`Keeping ${name} bright`, "Everything behind it is darker."];
  title.textContent = a;
  detail.textContent = b;
  toggle.setAttribute("aria-checked", on);
  compare.forEach((b) => b.setAttribute("aria-pressed", String(on) === b.dataset.on));
  value.textContent = `${strength.value}%`;
  presets.forEach((p) => p.classList.toggle("on", p.dataset.strength === strength.value));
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
  describe();
}

function setOn(next) {
  on = next;
  fade();
  describe();
}

function setLifted(next) {
  if (lifted !== next) { lifted = next; fade(); describe(); }
}

for (const win of windows) {
  win.addEventListener("pointerdown", () => { touched = true; activate(win); });
  win.querySelector(".bar").addEventListener("click", () => activate(win)); // keyboard
}
toggle.addEventListener("click", () => { touched = true; setOn(!on); });
for (const b of compare) b.addEventListener("click", () => { touched = true; setOn(b.dataset.on === "true"); });
strength.addEventListener("input", () => {
  setOn(true);
});
for (const p of presets) p.addEventListener("click", () => { strength.value = p.dataset.strength; setOn(true); });
lift.addEventListener("pointerdown", (e) => { lift.setPointerCapture(e.pointerId); setLifted(true); });
for (const type of ["pointerup", "pointercancel", "blur"]) lift.addEventListener(type, () => setLifted(false));
lift.addEventListener("keydown", (e) => { if (e.key === " " || e.key === "Enter") { e.preventDefault(); setLifted(true); } });
lift.addEventListener("keyup", () => setLifted(false));

// Start as a normal busy desktop, then switch Focusee on once the demo has been on screen for a moment.
activate(stage.querySelector(".draft"));
new IntersectionObserver(([entry], observer) => {
  if (!entry.isIntersecting) return;
  observer.disconnect();
  setTimeout(() => { if (!touched) setOn(true); }, 1600);
}, { threshold: 0.6 }).observe(stage);

// "It tells you what it's doing": the app's own wording for each situation.
const situations = {
  working: ["Keeping Safari bright", "Everything behind it is darker.", true],
  full: ["Nothing to dim in full screen", "Dimming comes back on your desktop.", true],
  paused: ["Paused", "Dimming comes back at 3:15 PM.", false],
  excluded: ["Not dimming for Final Cut Pro", "You turned it off for this app.", true],
  off: ["Dimming is off", "All your windows look normal.", false],
};
const states = [...document.querySelectorAll("[data-state]")];
for (const button of states) button.addEventListener("click", () => {
  const [t, d, isOn] = situations[button.dataset.state];
  document.getElementById("s-title").textContent = t;
  document.getElementById("s-detail").textContent = d;
  document.getElementById("s-toggle").dataset.on = isOn;
  states.forEach((b) => b.setAttribute("aria-pressed", b === button));
});
