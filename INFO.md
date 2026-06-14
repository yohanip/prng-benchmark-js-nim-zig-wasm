# Why Zig Was Slower Than Nim

## Root Cause: Debug vs Release Build

**Zig** was compiled without optimization flags (`zig build-exe src/random.zig`), which defaults to **debug mode**. The resulting binary was 14 MB.

**Nim** was compiled with `-d:release`, enabling full optimizations. The resulting binary was 124 KB.

## Impact of Optimization

Recompiling Zig with `-O ReleaseFast` shrank the binary from 14 MB → 3.8 MB and transformed performance:

| Benchmark   | Zig Debug  | Zig ReleaseFast | Nim Release |
|-------------|-----------|----------------|-------------|
| stdRandom   | 1563.66ms | 35.77ms        | 74.07ms     |
| customPRNG  | 204.58ms  | 34.22ms        | 33.45ms     |
| blake3Seed  | 84811.61ms| 4489.50ms      | 3220.85ms   |

With ReleaseFast, Zig is the fastest for `stdRandom` and competitive on `customPRNG`. Only `blake3Seed` trails Nim by ~39%.

## Why blake3Seed Still Lags

Zig uses `std.crypto.hash.Blake3` (Zig-native implementation). Nim embeds the official BLAKE3 C source, which is more mature and aggressively optimized. The C version benefits from years of platform-specific tuning that Zig's native port may lack.

## Build Configuration Matters

Neither language optimizes by default. Zig's debug mode is especially expensive because it inserts runtime safety checks (bounds, overflow, etc.) even in hot loops. The fix is simple: pass `-O ReleaseFast` to `zig build-exe`.

---

# WebAssembly Build Guide

## Overview

The three benchmark suites compile to WebAssembly for in-browser execution:

| Language | Target | Build Command |
|----------|--------|---------------|
| JavaScript | plain JS (browser) | hand-written `src/html/random.js`, copied to `public/` during build |
| Zig | `wasm32-freestanding` | `zig build-exe src/random_wasm.zig -target wasm32-freestanding -O ReleaseFast -femit-bin=public/random_zig.wasm --export=benchStdRandom --export=benchCustomPRNG --export=benchBlake3Seeded` |
| Nim | Emscripten via `emcc` | `nim compile --os:any --cpu:wasm32 -d:emscripten -d:release --gcc.exe:emcc --gcc.linkerexe:emcc --passC:-O3 --passL:-O3 --passL:"-sEXPORTED_FUNCTIONS=_benchStdRandom,_benchCustomPRNG,_benchBlake3Seeded" --out:public/random_nim.js src/random_wasm.nim` |

## Key Details

### Zig (`wasm32-freestanding`)
- Functions must be marked `export fn` AND require `--export=<name>` flags on the command line to appear in the WASM export table. The `export` keyword alone is insufficient in Zig 0.16.
- Pure computation only — no I/O, no OS calls. The Zig WASM binary has zero imports.
- JS loads it via `WebAssembly.instantiate()` and calls `exports.benchStdRandom(iterations, seed)` etc.
- Timing is done in JS with `performance.now()` around each call.
- `std.crypto.hash.Blake3` works in WASM — it is pure computation with no platform dependencies.

### Nim (Emscripten via `emcc`)
- Nim's built-in C compiler backend doesn't list `emcc` as a known compiler, but `--gcc.exe:emcc --gcc.linkerexe:emcc` overrides the compiler and linker to Emscripten's `emcc`.
- The `--os:any --cpu:wasm32 -d:emscripten` flags target bare-metal WASM with Emscripten runtime support.
- `{.compile: "file.c".}` pragmas work — Emscripten compiles the BLAKE3 C sources alongside the generated Nim C code.
- `EXPORTED_FUNCTIONS` must list every exported function with a leading underscore (e.g., `_benchStdRandom`).
- Emscripten generates two files: `random_nim.js` (loader/glue code) and `random_nim.wasm` (compiled module).
- `--passC:-O3 --passL:-O3` passes `-O3` to emcc, which enables aggressive optimization and minification, shrinking the WASM from 51KB to 15KB and the JS glue from 58KB to 8.4KB.
- The `Module` global variable must be configured BEFORE loading the Emscripten JS file. Set `Module['onRuntimeInitialized']` to get a callback when the WASM module is ready.
- Call exported functions as `Module._benchStdRandom(iterations, seed)`.

### JavaScript (browser)
- The `src/html/random.js` is a self-contained script that does NOT require any imports.
- Uses `Math.random()` for stdRandom, hand-written Xorshift32 for customPRNG, and a pure-JS SHA-256 implementation for the hash benchmark (since Web Crypto API's `subtle.digest` is async-only and impractical for 10M iterations).
- The SHA-256 processes one 64-byte block per iteration, which is comparable in work to one BLAKE3 compression call.

### BigInt Requirement (both)
- WASM `i64` parameters and return values must be passed as JavaScript `BigInt` (e.g., `12345n` instead of `12345`).
- Zig and Nim Wasm modules export `{benchStdRandom, benchCustomPRNG}(iterations: u32, seed: u64) -> u64` — the `seed` and return value are BigInt.
- `benchBlake3Seeded(iterations: u32) -> u64` takes a Number and returns a BigInt.
- Failing to pass BigInt causes `TypeError: Cannot convert X to a BigInt`.

## Running

```bash
# Build everything (native + WASM)
./build.sh
# Serve the WASM/HTML page
basic-http-server public/

# Open http://localhost:4000 in a browser and click "Run Benchmark"

# Run WASM browser tests at:
#   http://localhost:4000/tests/

# Run Node.js unit tests:
#   npm test
```

## File Layout

```
src/
  random.ts             — TypeScript benchmark source
  random.zig            — Zig native benchmark source
  random.nim            — Nim native benchmark source (+ blake3 C)
  random_wasm.zig       — Zig WASM module source
  random_wasm.nim       — Nim WASM module source
  blake3/               — BLAKE3 C sources (compiled by Nim)
  html/
    index.html          — Benchmark page with Run button and results table
    random.js           — Plain JS benchmark (browser-compatible)
    favicon.png         — Browser tab icon
    tests/index.html    — WASM unit tests (browser environment)
public/                 — Compiled/generated output (served by basic-http-server)
  index.html            — Copied from src/html/
  random.js             — Copied from src/html/
  random_zig.wasm       — Zig WASM module (39 KB)
  random_nim.js         — Nim Emscripten loader (8.4 KB, -O3 minified)
  random_nim.wasm       — Nim WASM module (15 KB, -O3 optimized)
  favicon.png           — Copied from src/html/
  tests/index.html      — Copied from src/html/tests/
tests/
  zig_wasm.test.js      — Vitest tests for Zig WASM (Node.js)
  nim_wasm.test.js      — Vitest tests for Nim WASM (Node.js)
```
