import std/[random, monotimes, times, strformat, sysrand]

# BLAKE3 C sources compiled alongside the Nim code
{.compile: "blake3/blake3.c".}
{.compile: "blake3/blake3_dispatch.c".}
{.compile: "blake3/blake3_portable.c".}
{.passC: "-DBLAKE3_NO_AVX2 -DBLAKE3_NO_AVX512 -DBLAKE3_NO_SSE41 -DBLAKE3_NO_SSE2".}

# BLAKE3 C API bindings
proc blake3_hasher_init(h: pointer) {.importc: "blake3_hasher_init".}
proc blake3_hasher_update(h: pointer, data: pointer, len: csize_t) {.importc: "blake3_hasher_update".}
proc blake3_hasher_finalize(h: pointer, output: pointer, output_len: csize_t) {.importc: "blake3_hasher_finalize".}

# Blackhole sink — prevents the optimizer from eliding the computation
var blackhole {.exportc.}: uint64

# Xorshift64 PRNG for the custom benchmark
type Xorshift64 = object
    state: uint64

proc initXorshift64(seed: uint64): Xorshift64 =
    result.state = if seed == 0: 1'u64 else: seed

proc next(self: var Xorshift64): uint64 =
    var x = self.state
    x = x xor (x shl 13)
    x = x xor (x shr 7)
    x = x xor (x shl 17)
    self.state = x
    return x

# Benchmark 1: stdlib PRNG via initRand
proc benchStdRandom(iterations: int, seed: int64): float64 =
    var rng = initRand(seed)
    var sum: uint64 = 0
    let start = getMonoTime()
    for _ in 0..<iterations:
        sum = sum xor rng.next()
    let finish = getMonoTime()
    blackhole = blackhole xor sum
    return (finish - start).inNanoseconds.float64 / 1_000_000.0

# Benchmark 2: custom Xorshift64 PRNG
proc benchCustomPRNG(iterations: int, seed: uint64): float64 =
    var prng = initXorshift64(seed)
    var sum: uint64 = 0
    let start = getMonoTime()
    for _ in 0..<iterations:
        sum = sum xor prng.next()
    let finish = getMonoTime()
    blackhole = blackhole xor sum
    return (finish - start).inNanoseconds.float64 / 1_000_000.0

# Benchmark 3: BLAKE3(seed || nonce) via embedded C library
proc benchBlake3Seeded(iterations: int): float64 =
    var key: array[32, uint8]
    discard urandom(key)
    var buf: array[40, uint8]
    for i in 0..<32:
        buf[i] = key[i]
    var hasher: array[712, uint8]
    var output: array[8, uint8]
    var sum: uint64 = 0
    let start = getMonoTime()
    for i in 0..<iterations:
        cast[ptr uint64](addr buf[32])[] = i.uint64
        blake3_hasher_init(addr hasher)
        blake3_hasher_update(addr hasher, addr buf, 40)
        blake3_hasher_finalize(addr hasher, addr output, 8)
        sum = sum xor cast[ptr uint64](addr output[0])[]
    let finish = getMonoTime()
    blackhole = blackhole xor sum
    return (finish - start).inNanoseconds.float64 / 1_000_000.0

when isMainModule:
    let iterations = 10_000_000
    let seed: int64 = 12345
    echo fmt"std    {benchStdRandom(iterations, seed):.2f}ms"
    echo fmt"custom {benchCustomPRNG(iterations, seed.uint64):.2f}ms"
    echo fmt"hash   {benchBlake3Seeded(iterations):.2f}ms"
