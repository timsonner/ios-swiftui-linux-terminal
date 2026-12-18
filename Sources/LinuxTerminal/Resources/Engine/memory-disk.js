const readOnlyFlag = 1;

export function createMemoryDisk(bytes) {
  const data = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  const size = data.byteLength - (data.byteLength % 512);
  return {
    size,
    flags: readOnlyFlag,
    readOnly: true,
    persistent: false,
    read(off, views) {
      let cursor = off;
      for (const view of views) {
        const end = cursor + view.byteLength;
        if (cursor < 0 || end > size) {
          const error = new Error("read past end");
          error.code = "EIO";
          throw error;
        }
        view.set(data.subarray(cursor, end));
        cursor = end;
      }
    },
    write() {
      const error = new Error("read only disk");
      error.code = "EROFS";
      throw error;
    },
  };
}
