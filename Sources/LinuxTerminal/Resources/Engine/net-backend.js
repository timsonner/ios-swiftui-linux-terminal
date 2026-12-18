import { base64ToBytes, bytesToBase64, callSwift } from "./bridge.js";

const highWater = 1024 * 1024;
const lowWater = 256 * 1024;

export function createNetBackend() {
  const conns = new Map();
  let nextConn = 1;

  function updatePause(state) {
    const shouldPause = state.kernelPaused || state.queued > highWater;
    const shouldResume = !state.kernelPaused && state.queued < lowWater;
    if (!state.swiftPaused && shouldPause) {
      state.swiftPaused = true;
      callSwift("net.pause", { conn: state.id });
    } else if (state.swiftPaused && shouldResume) {
      state.swiftPaused = false;
      callSwift("net.resume", { conn: state.id });
    }
  }

  function pump(state) {
    if (state.closed || state.kernelPaused) return;
    while (state.queue.length > 0 && !state.kernelPaused && !state.closed) {
      const bytes = state.queue.shift();
      state.queued -= bytes.length;
      state.ev.onData(bytes);
    }
    updatePause(state);
  }

  function fail(state, code, message) {
    if (state.closed) return;
    state.closed = true;
    state.queue = [];
    state.queued = 0;
    const error = new Error(message || code || "connection closed");
    error.code = code || "ECONNRESET";
    state.ev.onClose(error);
  }

  const backend = {
    async lookup(name) {
      const reply = await callSwift("net.lookup", { name: String(name) });
      if (!reply.ok) {
        const error = new Error(reply.message || reply.code || "lookup failed");
        error.code = reply.code || "EIO";
        throw error;
      }
      return (reply.result && reply.result.addresses) || [];
    },
    connect(addr, ev) {
      const id = nextConn;
      nextConn += 1;
      const state = {
        id,
        ev,
        queue: [],
        queued: 0,
        kernelPaused: false,
        swiftPaused: false,
        closed: false,
        opened: false,
        localBuffered: 0,
      };
      conns.set(id, state);
      const host = addr && addr.host != null ? String(addr.host) : "";
      const port = addr && addr.port != null ? Number(addr.port) : 0;
      callSwift("net.connect", { conn: id, host, port, name: host }).then((reply) => {
        if (!reply.ok) fail(state, reply.code || "ECONNREFUSED", reply.message);
      }, (error) => {
        fail(state, "ECONNREFUSED", String(error && error.message || error));
      });
      return {
        write(data) {
          if (state.closed) return;
          const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
          state.localBuffered += bytes.length;
          callSwift("net.write", { conn: id, data: bytesToBase64(bytes) }).then((reply) => {
            if (!reply.ok) {
              fail(state, reply.code || "ECONNRESET", reply.message);
              return;
            }
            const buffered = reply.result && typeof reply.result.buffered === "number" ? reply.result.buffered : 0;
            state.localBuffered = buffered;
            if (buffered === 0 && !state.closed) ev.onDrain();
          });
        },
        end() {
          if (state.closed) return;
          callSwift("net.end", { conn: id });
        },
        destroy() {
          if (state.closed) return;
          state.closed = true;
          state.queue = [];
          state.queued = 0;
          callSwift("net.destroy", { conn: id });
        },
        pause() {
          state.kernelPaused = true;
          updatePause(state);
        },
        resume() {
          state.kernelPaused = false;
          updatePause(state);
          pump(state);
        },
        get buffered() {
          return state.localBuffered;
        },
      };
    },
    close() {
      for (const state of conns.values()) state.closed = true;
      conns.clear();
      callSwift("net.closeAll", {});
    },
  };

  function handle(event) {
    if (!event || typeof event !== "object") return;
    const state = conns.get(Number(event.conn));
    if (!state || state.closed) return;
    if (event.kind === "net.connected") {
      if (state.opened) return;
      state.opened = true;
      state.ev.onConnect();
      return;
    }
    if (event.kind === "net.data") {
      const bytes = base64ToBytes(event.data || "");
      if (bytes.length === 0) return;
      state.queue.push(bytes);
      state.queued += bytes.length;
      updatePause(state);
      pump(state);
      return;
    }
    if (event.kind === "net.end") {
      state.ev.onEnd();
      return;
    }
    if (event.kind === "net.drain") {
      state.localBuffered = 0;
      state.ev.onDrain();
      return;
    }
    if (event.kind === "net.close") {
      if (event.error) fail(state, event.code || "ECONNRESET", String(event.error));
      else {
        state.closed = true;
        state.queue = [];
        state.queued = 0;
        state.ev.onClose(null);
      }
    }
  }

  return { backend, handle, close: () => backend.close() };
}
