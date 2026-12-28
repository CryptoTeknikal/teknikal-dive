const byId = (id) => document.getElementById(id);
const tell = (message) => chrome.webview.postMessage(message);
const listen = (handlers) =>
  chrome.webview.addEventListener("message", ({ data }) => Object.keys(data).forEach((name) => handlers[name]?.(data[name])));

addEventListener("keydown", (event) => {
  if (!event.ctrlKey || event.altKey) return;
  const size = { "+": "bigger", "=": "bigger", "-": "smaller" }[event.key];
  if (!size) return;
  event.preventDefault();
  tell({ do: size });
});
