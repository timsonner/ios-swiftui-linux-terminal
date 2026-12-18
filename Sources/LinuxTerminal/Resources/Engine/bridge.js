let nextId = 1;

export function bytesToBase64(bytes) {
  const source = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let binary = "";
  const step = 0x8000;
  for (let index = 0; index < source.length; index += step) {
    binary += String.fromCharCode(...source.subarray(index, index + step));
  }
  return btoa(binary);
}

export function base64ToBytes(text) {
  if (!text) return new Uint8Array();
  const binary = atob(text);
  const out = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    out[index] = binary.charCodeAt(index);
  }
  return out;
}

export function callSwift(op, fields) {
  const id = nextId;
  nextId += 1;
  const payload = Object.assign({ id, op }, fields || {});
  const handlers = window.webkit && window.webkit.messageHandlers;
  const handler = handlers && handlers.linuxterm;
  if (!handler || typeof handler.postMessage !== "function") {
    return Promise.resolve({ id, ok: false, code: "EIO", message: "bridge missing" });
  }
  return Promise.resolve(handler.postMessage(payload)).then((reply) => {
    if (!reply || typeof reply !== "object") {
      return { id, ok: false, code: "EIO", message: "empty reply" };
    }
    return reply;
  }, (error) => {
    return { id, ok: false, code: "EIO", message: String(error && error.message || error) };
  });
}

export function postEvent(event) {
  return callSwift("event", event || {});
}
