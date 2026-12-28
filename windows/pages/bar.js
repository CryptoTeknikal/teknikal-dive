const bar = byId("bar");
const words = byId("words");
const slack = 4;
let press = null;
let wasDragged = false;

const icon = (button, name) => button.querySelector("use").setAttribute("href", `icons.svg#${name}`);
const name = (button, text) => { button.title = text; button.setAttribute("aria-label", text); };

const fit = () => {
  const { width, height } = bar.getBoundingClientRect();
  tell({ do: "fit", width: Math.ceil(width * devicePixelRatio), height: Math.ceil(height * devicePixelRatio) });
};

const show = (state) => {
  document.documentElement.style.setProperty("--scale", state.textSize / 13);
  byId("line").hidden = !state.line;
  byId("line").textContent = state.line;
  byId("line").className = state.isProblem ? "problem" : "";
  byId("asking").hidden = !state.question;
  byId("question").textContent = state.question ?? "";
  byId("go").hidden = !state.isHolding;
  byId("stop").hidden = !state.isBusy && !state.isSpeaking;
  const isOn = state.isListening || state.isHearing;
  byId("mic").className = [isOn ? "on" : "", state.isHearing ? "hearing" : ""].join(" ").trim();
  name(byId("mic"), state.isListening ? "Stop listening" : "Listen until tapped again");
  words.placeholder = state.isHearing ? "Hearing you..." : state.isListening ? "Listening, just talk" : "Tap the mic, or type";
  byId("asks").classList.toggle("on", state.asksFirst);
  icon(byId("asks"), state.asksFirst ? "hand" : "hand-off");
  name(byId("asks"), state.asksFirst ? "Stop asking before it sends, deletes or pays" : "Ask before it sends, deletes or pays");
  byId("aloud").classList.toggle("on", state.readsAloud);
  icon(byId("aloud"), state.readsAloud ? "speaker" : "speaker-off");
  name(byId("aloud"), state.readsAloud ? "Stop reading replies aloud" : "Read replies aloud");
  fit();
};

listen({ state: show, level: (level) => document.documentElement.style.setProperty("--level", level) });

new ResizeObserver(fit).observe(bar);

const send = () => {
  const text = words.value.trim();
  words.value = "";
  words.blur();
  if (text) tell({ do: "say", text });
};

const isEditing = (target) => target === words && document.activeElement === words && words.value;

addEventListener("pointerdown", (event) => {
  wasDragged = false;
  press = event.button === 0 && !isEditing(event.target) ? { x: event.screenX, y: event.screenY } : null;
  if (press) tell("press");
});
addEventListener("mousedown", (event) => { if (event.target === words && !isEditing(words)) event.preventDefault(); });
addEventListener("pointermove", (event) => {
  if (!press || !(event.buttons & 1)) return;
  if (Math.hypot(event.screenX - press.x, event.screenY - press.y) < slack) return;
  press = null;
  wasDragged = true;
  tell("drag");
});
addEventListener("click", (event) => {
  if (!wasDragged) return;
  wasDragged = false;
  event.preventDefault();
  event.stopImmediatePropagation();
}, true);

words.addEventListener("click", () => { tell({ do: "keys" }); words.focus(); });
words.addEventListener("keydown", (event) => { if (event.key === "Enter" && !event.isComposing) send(); });
byId("allow").onclick = () => tell({ do: "answer", yes: true });
byId("no").onclick = () => tell({ do: "answer", yes: false });
byId("mic").onclick = () => tell({ do: "listen" });
byId("go").onclick = () => tell({ do: "carryOn" });
byId("stop").onclick = () => tell({ do: "stop" });
byId("asks").onclick = () => tell({ do: "toggle", name: "asksFirst" });
byId("aloud").onclick = () => tell({ do: "toggle", name: "readsAloud" });
byId("hide").onclick = () => tell({ do: "hide" });
