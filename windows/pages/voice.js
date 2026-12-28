const heardRate = 16000;
const spokenRate = 24000;
let microphone = null;
let opening = null;
let speaker = null;
let sound = null;

const asText = (samples) => btoa(String.fromCharCode(...new Uint8Array(samples.buffer)));
const asSamples = (text) => new Int16Array(Uint8Array.from(atob(text), (letter) => letter.charCodeAt(0)).buffer);

const problems = {
  NotAllowedError: "Windows keeps the microphone from Teknikal Dive: turn on Let desktop apps access your microphone",
  NotFoundError: "No microphone found",
};

const open = async () => {
  const stream = await navigator.mediaDevices.getUserMedia({
    audio: { echoCancellation: true, noiseSuppression: false, autoGainControl: false, channelCount: 1 },
  });
  const context = new AudioContext({ sampleRate: heardRate });
  await context.audioWorklet.addModule("frames.js");
  const frames = new AudioWorkletNode(context, "frames", { numberOfOutputs: 0 });
  frames.port.onmessage = ({ data }) => tell({ do: "frame", samples: asText(data) });
  context.createMediaStreamSource(stream).connect(frames);
  stream.getAudioTracks()[0].onended = () => { close(); tell({ do: "microphoneLost" }); };
  microphone = { stream, context };
};

const close = () => {
  microphone?.stream.getTracks().forEach((track) => track.stop());
  microphone?.context.close();
  microphone = null;
};

const hear = async (isWanted) => {
  await opening;
  if (!isWanted) return close();
  if (microphone) return tell({ do: "microphone", problem: "" });
  opening = open().then(() => "", (error) => problems[error.name] ?? `The microphone did not start: ${error.message}`);
  const problem = await opening;
  opening = null;
  tell({ do: "microphone", problem });
};

const silence = () => {
  if (!sound) return;
  sound.onended = null;
  sound.stop();
  sound = null;
};

const play = async ({ id, samples }) => {
  silence();
  speaker ??= new AudioContext({ sampleRate: spokenRate });
  await speaker.resume();
  const heard = asSamples(samples);
  const buffer = speaker.createBuffer(1, heard.length, spokenRate);
  buffer.copyToChannel(Float32Array.from(heard, (sample) => sample / 32768), 0);
  sound = new AudioBufferSourceNode(speaker, { buffer });
  sound.connect(speaker.destination);
  sound.onended = () => { sound = null; tell({ do: "played", id }); };
  sound.start();
};

listen({
  hear, play, silence,
  pause: (isPaused) => (isPaused ? speaker?.suspend() : speaker?.resume()),
});
