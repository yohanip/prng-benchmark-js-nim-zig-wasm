import { readFileSync } from 'fs';
import { resolve, dirname } from 'path';
import { fileURLToPath } from 'url';
import { describe, it, expect, beforeAll } from 'vitest';

const __dirname = dirname(fileURLToPath(import.meta.url));
const wasmDir = resolve(__dirname, '..', 'public');
const nimJsPath = resolve(wasmDir, 'random_nim.js');

describe('Nim WASM module (Emscripten)', () => {
  let Module;

  beforeAll(async () => {
    const nimJs = readFileSync(nimJsPath, 'utf8');

    // The Emscripten-generated JS uses require() and expects a browser-like
    // global scope. We provide the necessary stubs and evaluate it with the
    // Module object already configured.

    // Stub out window/document for Emscripten
    if (typeof globalThis.window === 'undefined') {
      globalThis.window = globalThis;
    }
    if (typeof globalThis.document === 'undefined') {
      globalThis.document = { createElement: () => ({}) };
    }

    const origRequire = globalThis.require;
    const origDirname = globalThis.__dirname;
    const fsMod = await import('fs');
    globalThis.require = (name) => {
      if (name === 'fs') return fsMod.default || fsMod;
      if (origRequire) return origRequire(name);
      return {};
    };
    globalThis.__dirname = wasmDir;

    // Set up the Module object
    const nimModule = {};
    nimModule['locateFile'] = (path) => resolve(wasmDir, path);
    globalThis.Module = nimModule;

    await new Promise((resolve, reject) => {
      nimModule['onRuntimeInitialized'] = resolve;
      nimModule['onAbort'] = reject;

      // Evaluate Emscripten code via indirect eval (global scope)
      (0, eval)(nimJs);
    });

    Module = nimModule;
  }, 30000);

  it('exports all three benchmark functions', () => {
    expect(Module._benchStdRandom).toBeDefined();
    expect(Module._benchCustomPRNG).toBeDefined();
    expect(Module._benchBlake3Seeded).toBeDefined();
  });

  it('benchStdRandom returns expected checksum', () => {
    const result = Module._benchStdRandom(1000, 12345n);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(3986307280n);
  });

  it('benchCustomPRNG returns expected checksum', () => {
    const result = Module._benchCustomPRNG(1000, 12345n);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(4232094345n);
  });

  it('benchBlake3Seeded returns expected checksum', () => {
    const result = Module._benchBlake3Seeded(100);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(-4100170690354712338n);
  });

  it('handles zero iterations', () => {
    const r1 = Module._benchStdRandom(0, 42n);
    const r2 = Module._benchCustomPRNG(0, 42n);
    const r3 = Module._benchBlake3Seeded(0);
    expect(r1).toBe(0n);
    expect(r2).toBe(0n);
    expect(r3).toBe(0n);
  });

  it('matches Zig WASM checksums for identical inputs', () => {
    const r1 = Module._benchStdRandom(1000, 12345n);
    const r2 = Module._benchCustomPRNG(1000, 12345n);
    const r3 = Module._benchBlake3Seeded(100);
    expect(r1).toBe(3986307280n);
    expect(r2).toBe(4232094345n);
    expect(r3).toBe(-4100170690354712338n);
  });
});
