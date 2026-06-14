// CLI benchmark harness for Zig + Nim WASM modules
// Usage: node bench_wasm.mjs [zig|nim]  — omit arg to run both
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, resolve } from 'path';

const __dirname = dirname(fileURLToPath(import.meta.url));
const wasmDir = resolve(__dirname, 'public');
const ITER = 10_000_000;
const target = process.argv[2];

const bench = (fn, ...args) => {
  const start = performance.now();
  const ret = fn(...args);
  return { elapsed: (performance.now() - start).toFixed(2) + 'ms', checksum: ret };
};

// Load Zig WASM (zero imports — pure computation)
if (target === 'zig' || !target) {
  const zigBuf = readFileSync(resolve(wasmDir, 'random_zig.wasm'));
  const zigMod = await WebAssembly.instantiate(zigBuf, {});
  const z = zigMod.instance.exports;
  console.log('std    ' + bench(z.benchStdRandom, ITER, 12345n).elapsed);
  console.log('custom ' + bench(z.benchCustomPRNG, ITER, 12345n).elapsed);
  console.log('hash   ' + bench(z.benchBlake3Seeded, ITER).elapsed);
}

// Load Nim WASM via Emscripten glue (needs global stubs)
if (target === 'nim' || !target) {
  if (typeof globalThis.window === 'undefined') globalThis.window = globalThis;
  if (typeof globalThis.document === 'undefined') globalThis.document = { createElement: () => ({}) };
  const origReq = globalThis.require;
  const fsMod = await import('fs');
  globalThis.require = (n) => { if (n === 'fs') return fsMod.default || fsMod; if (origReq) return origReq(n); return {}; };
  globalThis.__dirname = wasmDir;

  const nimJs = readFileSync(resolve(wasmDir, 'random_nim.js'), 'utf8');
  const nimModule = {};
  nimModule['locateFile'] = (p) => resolve(wasmDir, p);
  globalThis.Module = nimModule;
  await new Promise((resolve, reject) => {
    nimModule['onRuntimeInitialized'] = resolve;
    nimModule['onAbort'] = reject;
    (0, eval)(nimJs);
  });

  console.log('std    ' + bench(nimModule._benchStdRandom, ITER, 12345n).elapsed);
  console.log('custom ' + bench(nimModule._benchCustomPRNG, ITER, 12345n).elapsed);
  console.log('hash   ' + bench(nimModule._benchBlake3Seeded, ITER).elapsed);
}
