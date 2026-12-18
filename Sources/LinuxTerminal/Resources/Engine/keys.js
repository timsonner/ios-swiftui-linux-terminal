export function createKeyLatch(onRelease) {
  let latched = false;
  return {
    set(on) {
      latched = !!on;
    },
    map(data) {
      if (!latched) return data;
      latched = false;
      if (typeof onRelease === "function") onRelease();
      if (typeof data !== "string" || [...data].length !== 1) return data;
      const code = data.charCodeAt(0);
      let mapped = code;
      if (code >= 97 && code <= 122) mapped = code - 96;
      else if (code >= 64 && code <= 95) mapped = code - 64;
      else return data;
      if (mapped < 0 || mapped > 31) return data;
      return String.fromCharCode(mapped);
    },
  };
}
