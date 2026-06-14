# PRNG Benchmark

Compares pseudo-random number generator performance across JavaScript (TypeScript), Zig, and Nim — both as native CLI binaries and as WebAssembly modules in the browser.

## Benchmarks

All three run **10 million iterations** and measure elapsed time:

| Benchmark | Description |
|-----------|-------------|
| `stdRandom` | Standard library PRNG (`Math.random()`, `std.crypto.random`, `initRand`) |
| `customPRNG` | Hand-written Xorshift32/Xorshift64 |
| `blake3Seed` | CSPRNG: `random = first 64 bits of blake3(seed \|\| nonce)` |

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Node.js | ≥ 22 | TypeScript compilation + JS runtime + test runner (vitest) |
| Zig | 0.16.0 | Native + WASM compilation |
| Nim | 2.2.10 | Native + WASM compilation (WASM via Emscripten) |
| Emscripten | 4.0.12 | Nim WASM backend |
| basic-http-server | 0.8.1 | Serving the WASM page (optional) |

## Usage

### Native benchmarks

```bash
./build.sh            # compiles all + runs benchmarks, prints results table
./build.sh --no-build # runs existing binaries only (skip compilation)
```

### WASM benchmarks in browser

```bash
./build.sh
basic-http-server public/
# Open http://localhost:4000, click "Run Benchmark"
```

### Tests

**Node.js unit tests** — validate WASM export checksums in vitest:
```bash
npm test
```

**Browser test page** — same checksum validation in a real browser environment:
```bash
basic-http-server public/
# Open http://localhost:4000/tests/
```

## Project Layout

```
src/
  random.ts              TypeScript source (compiles to out/random.js)
  random.zig             Zig native source (compiles to out/random.zig.out)
  random.nim             Nim native source (compiles to out/random.nim.out)
  random_wasm.zig        Zig WASM source (compiles to public/random_zig.wasm)
  random_wasm.nim        Nim WASM source (compiles to public/random_nim.js + .wasm)
  blake3/                BLAKE3 C source compiled by Nim
  html/                  Browser source files (copied to public/ during build)
    index.html           Benchmark page with Run button and progress log
    random.js            Plain JS benchmark (browser-compatible)
    favicon.png          Browser tab icon
    tests/index.html     Browser WASM unit tests
out/                     Native binary output
public/                  Generated output (served by basic-http-server)
  index.html             Copied from src/html/
  random.js              Copied from src/html/
  random_zig.wasm        Zig WASM module
  random_nim.js          Nim Emscripten loader
  random_nim.wasm        Nim WASM module
  favicon.png            Copied from src/html/
  tests/index.html       Copied from src/html/tests/
tests/
  zig_wasm.test.js       Vitest tests for Zig WASM module
  nim_wasm.test.js       Vitest tests for Nim WASM module (via Emscripten)
bench_wasm.mjs           Node.js script to benchmark Zig + Nim WASM modules
build.sh                 Compile everything + run native + WASM benchmarks
```

## Notes

- Zig uses `std.crypto.hash.Blake3`; Nim embeds the official BLAKE3 C source
- The browser JS version uses SHA-256 (pure JS, synchronous) instead of BLAKE3 because Web Crypto's `subtle.digest` is async-only and impractical at 10M iterations
- WASM timing is done from JavaScript via `performance.now()`
- See `INFO.md` for detailed WASM build steps and optimization analysis
