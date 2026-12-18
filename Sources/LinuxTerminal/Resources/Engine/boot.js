import { base64ToBytes, callSwift, postEvent } from "./bridge.js";
import { createHostFs } from "./host-fs.js";
import { createKeyLatch } from "./keys.js";
import { createMemoryDisk } from "./memory-disk.js";
import { createNetBackend } from "./net-backend.js";

const params = new URLSearchParams(location.search);
const initialFont = Number(params.get("font")) || 14;
const earlyEvents = [];
let sink = (event) => {
  earlyEvents.push(event);
};

window.linuxtermBridge = {
  deliver(events) {
    if (!Array.isArray(events)) return;
    for (const event of events) sink(event);
  },
};

const latch = createKeyLatch(() => {
  postEvent({ kind: "ctrlLatch", detail: "false" });
});

let term = null;
let fitAddon = null;
let vm = null;
const pendingInput = [];

function currentSize() {
  const cols = term && term.cols ? term.cols : 80;
  const rows = term && term.rows ? term.rows : 24;
  return { cols, rows };
}

window.linuxterm = {
  sendInput(text) {
    const value = String(text ?? "");
    if (vm) vm.write(value);
    else pendingInput.push(value);
  },
  sendBytesBase64(b64) {
    const bytes = base64ToBytes(b64 || "");
    if (vm) vm.write(bytes);
    else pendingInput.push(bytes);
  },
  fit() {
    if (!fitAddon) return;
    try {
      fitAddon.fit();
    } catch (_error) {
    }
  },
  async sync() {
    if (!vm) return false;
    try {
      return await vm.sync({ timeout: 1500 });
    } catch (_error) {
      return false;
    }
  },
  focus() {
    if (term) term.focus();
  },
  blur() {
    if (term) term.blur();
    if (document.activeElement && typeof document.activeElement.blur === "function") {
      document.activeElement.blur();
    }
  },
  setFontSize(size) {
    const next = Number(size);
    if (!term || !Number.isFinite(next)) return;
    term.options.fontSize = next;
    if (fitAddon) fitAddon.fit();
  },
  paste(text) {
    if (term) term.paste(String(text ?? ""));
  },
  setCtrlLatch(on) {
    latch.set(!!on);
  },
};

function openTerminal(Terminal, FitAddon) {
  const host = document.getElementById("terminal");
  term = new Terminal({
    convertEol: false,
    scrollback: 5000,
    fontFamily: "ui-monospace, SFMono-Regular, Menlo, monospace",
    fontSize: initialFont,
    screenReaderMode: true,
    cursorBlink: true,
    theme: {
      background: "#000000",
      foreground: "#e8e8e8",
      cursor: "#e8e8e8",
    },
  });
  fitAddon = new FitAddon();
  term.loadAddon(fitAddon);
  term.open(host);
  const fit = () => {
    try {
      fitAddon.fit();
    } catch (_error) {
    }
  };
  fit();
  requestAnimationFrame(fit);
  if (typeof ResizeObserver === "function") {
    const observer = new ResizeObserver(fit);
    observer.observe(host);
  }
  term.onData((data) => {
    const mapped = latch.map(data);
    if (vm) vm.write(mapped);
    else pendingInput.push(mapped);
  });
  term.onResize(({ cols, rows }) => {
    if (vm) vm.resize(cols, rows);
  });
  term.onBell(() => {
    postEvent({ kind: "bell" });
  });
  term.onTitleChange((title) => {
    postEvent({ kind: "title", title: String(title || "") });
  });
}

async function boot() {
  await postEvent({ kind: "state", state: "booting", detail: "" });
  const uk = await import("./dist/web.mjs");
  const support = await uk.checkSupport();
  if (!support.ok) {
    const problems = Array.isArray(support.problems) ? support.problems.join("\n") : "";
    await postEvent({ kind: "state", state: "unsupported", detail: problems });
    return;
  }
  const xterm = await import("./xterm/xterm.mjs");
  const fitMod = await import("./xterm/addon-fit.mjs");
  if (typeof xterm.Terminal !== "function" || typeof fitMod.FitAddon !== "function") {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  openTerminal(xterm.Terminal, fitMod.FitAddon);
  let kernelResponse;
  try {
    kernelResponse = await fetch("./dist/unkernel.wasm");
  } catch (error) {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  if (!kernelResponse.ok) {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  const kernelBytes = await kernelResponse.arrayBuffer();
  const module = await WebAssembly.compile(kernelBytes);
  if (params.get("reset") === "1" && typeof uk.resetDataDisk === "function") {
    try {
      await uk.resetDataDisk();
    } catch (error) {
      await postEvent({ kind: "log", message: String(error && error.message || error) });
    }
  }
  const bundle = uk.bundledBoot(module);
  const template = bundle && bundle.datadisk;
  let data = null;
  if (!template) {
    await postEvent({
      kind: "state",
      state: "persistenceUnavailable",
      detail: "Changes will not be kept after closing",
    });
  } else {
    try {
      data = await uk.openDataDisk({ template });
      const notice = data && data.notice ? String(data.notice) : "";
      if (!data || !data.persistent || notice) {
        await postEvent({
          kind: "state",
          state: "persistenceUnavailable",
          detail: notice || "Changes will not be kept after closing",
        });
      }
    } catch (error) {
      data = null;
      await postEvent({
        kind: "state",
        state: "persistenceUnavailable",
        detail: String(error && error.message || error),
      });
    }
  }
  let alpineResponse;
  try {
    alpineResponse = await fetch("./distros/alpine.erofs");
  } catch (_error) {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  if (!alpineResponse.ok) {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  const alpine = new Uint8Array(await alpineResponse.arrayBuffer());
  const distro = createMemoryDisk(alpine);
  if (!distro.size) {
    await postEvent({ kind: "state", state: "failed", detail: "Engine files missing" });
    return;
  }
  const net = createNetBackend();
  sink = (event) => net.handle(event);
  for (const event of earlyEvents.splice(0)) net.handle(event);
  const hostFs = createHostFs();
  const size = currentSize();
  vm = await uk.createKernel({
    kernel: module,
    distro,
    disks: data ? [data] : [],
    net: net.backend,
    mounts: {
      "/mnt/linux": { fs: hostFs, inodes: "path" },
    },
    memoryMiB: 512,
    memoryFallbackMiB: [384, 256],
    consoleSize: size,
    log: (message) => {
      postEvent({ kind: "log", message: String(message) });
    },
    onDiskError: (_index, error) => {
      postEvent({ kind: "log", message: "disk error: " + String(error && error.message || error) });
    },
    onOutput: (bytes) => {
      if (!term) return;
      term.write(new Uint8Array(bytes));
    },
  });
  for (const chunk of pendingInput.splice(0)) vm.write(chunk);
  vm.exited.then((result) => {
    const kind = result && result.kind ? String(result.kind) : "stopped";
    const code = result && result.code != null ? String(result.code) : "";
    const reason = result && result.reason ? String(result.reason) : "";
    postEvent({ kind: "state", state: "exited", detail: [kind, code, reason].join("\n") });
  });
  window.addEventListener("pagehide", () => {
    net.close();
    if (vm) vm.sync({ timeout: 500 }).catch(() => {});
  });
  await postEvent({ kind: "state", state: "ready", detail: "" });
}

boot().catch((error) => {
  const message = String(error && error.message || error);
  const missing = /failed to fetch|not found|404/i.test(message);
  postEvent({
    kind: "state",
    state: "failed",
    detail: missing ? "Engine files missing" : message,
  });
});
