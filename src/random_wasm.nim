# BLAKE3 C sources compiled alongside the Nim code for WASM
{.compile: "blake3/blake3.c".}
{.compile: "blake3/blake3_dispatch.c".}
{.compile: "blake3/blake3_portable.c".}
{.passC: "-DBLAKE3_NO_AVX2 -DBLAKE3_NO_AVX512 -DBLAKE3_NO_SSE41 -DBLAKE3_NO_SSE2".}

# BLAKE3 C API bindings
proc blake3_hasher_init(h: pointer) {.importc: "blake3_hasher_init".}
proc blake3_hasher_update(h: pointer, data: pointer, len: csize_t) {.importc: "blake3_hasher_update".}
proc blake3_hasher_finalize(h: pointer, output: pointer, output_len: csize_t) {.importc: "blake3_hasher_finalize".}

# LCG PRNG — used instead of std/random (std/random pulls sysrand which breaks in WASM)
proc lcgNext(state: var uint64): uint32 =
    state = state * 6364136223846793005'u64 + 1442695040888963407'u64
    result = uint32(state shr 32)

# Export 1: LCG-based stdlib PRNG simulation
proc benchStdRandom(iterations: uint32, seed: uint64): uint64 {.exportc.} =
    var state = seed
    var sum: uint64 = 0
    for i in 0'u32 ..< iterations:
        sum = sum xor uint64(lcgNext(state))
    return sum

# Export 2: custom Xorshift32 PRNG
proc benchCustomPRNG(iterations: uint32, seed: uint64): uint64 {.exportc.} =
    var s = uint32(seed)
    if s == 0: s = 1
    var sum: uint64 = 0
    for i in 0'u32 ..< iterations:
        var x = s
        x = x xor (x shl 13)
        x = x xor (x shr 7)
        x = x xor (x shl 17)
        s = x
        sum = sum xor uint64(s)
    return sum

# Export 3: BLAKE3(seed || nonce) via embedded C library
proc benchBlake3Seeded(iterations: uint32): uint64 {.exportc.} =
    var key: array[32, uint8]
    var buf: array[40, uint8]
    for i in 0..<32:
        buf[i] = key[i]
    var hasher: array[712, uint8]
    var output: array[8, uint8]
    var sum: uint64 = 0
    for i in 0'u32 ..< iterations:
        cast[ptr uint64](addr buf[32])[] = uint64(i)
        blake3_hasher_init(addr hasher)
        blake3_hasher_update(addr hasher, addr buf, 40)
        blake3_hasher_finalize(addr hasher, addr output, 8)
        sum = sum xor cast[ptr uint64](addr output[0])[]
    return sum
