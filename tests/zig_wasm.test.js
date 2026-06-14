import { readFileSync } from 'fs';
import { resolve, dirname } from 'path';
import { fileURLToPath } from 'url';
import { describe, it, expect, beforeAll } from 'vitest';

const __dirname = dirname(fileURLToPath(import.meta.url));
const wasmPath = resolve(__dirname, '..', 'public', 'random_zig.wasm');

let instance;

describe('Zig WASM module', () => {
  beforeAll(async () => {
    const buf = readFileSync(wasmPath);
    const mod = new WebAssembly.Module(buf);
    instance = new WebAssembly.Instance(mod);
  });

  it('exports all three benchmark functions', () => {
    expect(instance.exports.benchStdRandom).toBeDefined();
    expect(instance.exports.benchCustomPRNG).toBeDefined();
    expect(instance.exports.benchBlake3Seeded).toBeDefined();
  });

  it('benchStdRandom returns expected checksum', () => {
    const result = instance.exports.benchStdRandom(1000, 12345n);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(3986307280n);
  });

  it('benchCustomPRNG returns expected checksum', () => {
    const result = instance.exports.benchCustomPRNG(1000, 12345n);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(4232094345n);
  });

  it('benchBlake3Seeded returns expected checksum', () => {
    const result = instance.exports.benchBlake3Seeded(100);
    expect(typeof result).toBe('bigint');
    expect(result).toBe(-4100170690354712338n);
  });

  it('handles zero iterations', () => {
    const r1 = instance.exports.benchStdRandom(0, 42n);
    const r2 = instance.exports.benchCustomPRNG(0, 42n);
    const r3 = instance.exports.benchBlake3Seeded(0);
    expect(r1).toBe(0n);
    expect(r2).toBe(0n);
    expect(r3).toBe(0n);
  });

  it('handles large iteration counts', () => {
    const result = instance.exports.benchStdRandom(10_000_000, 12345n);
    expect(typeof result).toBe('bigint');
  });

  it('produces different checksums for different seeds', () => {
    const r1 = instance.exports.benchStdRandom(100, 1n);
    const r2 = instance.exports.benchStdRandom(100, 2n);
    expect(r1).not.toBe(r2);
  });
});
