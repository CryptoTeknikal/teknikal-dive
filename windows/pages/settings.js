const modifierKeys = ["Control", "Alt", "Shift", "Meta"];
let isRecording = false;

const fill = (select, choices, chosen) => {
  const wanted = JSON.stringify(choices);
  if (select.dataset.choices !== wanted) {
    select.replaceChildren(...choices.map(([value, text]) => new Option(text, value)));
    select.dataset.choices = wanted;
  }
  select.value = chosen;
};
const write = (input, text) => { if (document.activeElement !== input) input.value = text; };
const note = (id, text, isWarning) => {
  byId(id).textContent = text;
  byId(id).classList.toggle("warning", isWarning);
};

const show = (state) => {
  byId("claude").textContent = state.claude;
  byId("claudeMark").classList.toggle("done", state.isClaudeReady);
  byId("install").hidden = !state.isClaudeMissing;
  fill(byId("model"), state.models, state.model);
  fill(byId("provider"), state.providers, state.provider);
  fill(byId("language"), state.languages, state.language);
  fill(byId("voice"), state.voices, state.voice);
  write(byId("key"), state.key);
  write(byId("voiceKey"), state.voiceKey);
  write(byId("words"), state.words);
  byId("keyPage").dataset.open = state.keyPage;
  byId("readsAloud").checked = state.readsAloud;
  byId("asksFirst").checked = state.asksFirst;
  byId("voiceKeyRow").hidden = !state.readsAloud || state.provider === "elevenlabs";
  byId("voiceRow").hidden = !state.readsAloud;
  note("voiceNote", state.voiceProblem || "With ElevenLabs. While it listens, just talk and it goes quiet.", !!state.voiceProblem);
  note("asksNote", state.asksFirst
    ? "It waits for Allow or No."
    : "Off: it does everything at once. Move the mouse to hold it, Esc twice to stop it.", !state.asksFirst);
  note("hotkeyNote", state.isHotkeyTaken
    ? "Another app uses that one: pick other keys."
    : "Tap: listen until you tap again. Hold: listen while held.", state.isHotkeyTaken);
  if (!isRecording) byId("hotkey").textContent = state.hotkey;
};

listen({ settings: show });

for (const id of ["model", "provider", "language", "voice"]) byId(id).onchange = ({ target }) => tell({ do: "set", name: id, value: target.value });
for (const id of ["key", "voiceKey", "words"]) byId(id).oninput = ({ target }) => tell({ do: "set", name: id, value: target.value });
byId("readsAloud").onchange = ({ target }) => tell({ do: "set", name: "readsAloud", value: String(target.checked) });
byId("asksFirst").onchange = () => tell({ do: "toggle", name: "asksFirst" });
for (const link of document.querySelectorAll("a")) link.onclick = () => tell({ do: "open", address: link.dataset.open });
byId("check").onclick = () => tell({ do: "check" });
byId("try").onclick = (event) => { event.preventDefault(); tell({ do: "try" }); };

byId("hotkey").onclick = () => {
  isRecording = !isRecording;
  tell({ do: "recording", isOn: isRecording });
  if (isRecording) byId("hotkey").textContent = "Press the keys...";
};
addEventListener("keydown", (event) => {
  if (!isRecording) return;
  event.preventDefault();
  if (modifierKeys.includes(event.key)) return;
  const isFunctionKey = /^F\d+$/.test(event.key);
  if (!isFunctionKey && !event.ctrlKey && !event.altKey && !event.metaKey) return;
  const held = [["ctrl", event.ctrlKey], ["alt", event.altKey], ["shift", event.shiftKey], ["win", event.metaKey]];
  const letter = /^(Key|Digit)(.)$/.exec(event.code)?.[2] ?? (event.key === " " ? "space" : event.key);
  isRecording = false;
  tell({ do: "hotkey", keys: [...held.filter(([, isHeld]) => isHeld).map(([key]) => key), letter].join("+") });
});
