import { base64ToBytes, bytesToBase64, callSwift } from "./bridge.js";

function asError(reply) {
  const error = new Error((reply && (reply.message || reply.code)) || "EIO");
  error.code = (reply && reply.code) || "EIO";
  return error;
}

async function call(op, fields) {
  const reply = await callSwift(op, fields || {});
  if (!reply.ok) throw asError(reply);
  return reply.result || {};
}

function fileFrom(path, handle, attr) {
  return {
    async read(offset, length) {
      const result = await call("fs.read", { handle, offset, length });
      return base64ToBytes(result.data || "");
    },
    async write(offset, data) {
      const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
      const result = await call("fs.write", {
        handle,
        offset,
        data: bytesToBase64(bytes),
      });
      return typeof result.written === "number" ? result.written : 0;
    },
    async getattr() {
      return attr;
    },
    async setattr(next) {
      const fields = next && typeof next === "object" ? next : {};
      if (typeof fields.size === "number") {
        await call("fs.truncate", { handle, size: fields.size });
      }
      await call("fs.setattr", { path, attr: fields });
      Object.assign(attr, fields);
    },
    async fsync() {
      await call("fs.fsync", { handle });
    },
    async close() {
      await call("fs.close", { handle });
    },
  };
}

export function createHostFs() {
  return {
    async getattr(path) {
      const result = await call("fs.getattr", { path });
      return result.attr;
    },
    async readdir(path) {
      const result = await call("fs.readdir", { path });
      return result.entries || [];
    },
    async open(path, flags) {
      const result = await call("fs.open", { path, flags });
      return fileFrom(path, result.handle, result.attr);
    },
    async create(path, mode) {
      const result = await call("fs.create", { path, mode });
      return fileFrom(path, result.handle, result.attr);
    },
    async mkdir(path, mode) {
      await call("fs.mkdir", { path, mode });
    },
    async symlink(path, target) {
      await call("fs.symlink", { path, target });
    },
    async readlink(path) {
      const result = await call("fs.readlink", { path });
      return result.target || "";
    },
    async remove(path, dir) {
      await call("fs.remove", { path, dir: !!dir });
    },
    async rename(from, to) {
      await call("fs.rename", { from, to });
    },
    async link(target, path) {
      await call("fs.link", { target, path });
    },
    async setattr(path, attr) {
      await call("fs.setattr", { path, attr });
    },
    async statfs() {
      return await call("fs.statfs", {});
    },
    async close() {},
  };
}
