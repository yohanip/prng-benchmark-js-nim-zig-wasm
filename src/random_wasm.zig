const std = @import("std");

// Xorshift32 — WASM-target use only (u32 state, simpler than native Xorshift64)
const Xorshift32 = struct {
    state: u32,
    fn init(seed: u64) Xorshift32 {
        var s = @as(u32, @truncate(seed));
        if (s == 0) s = 1;
        return Xorshift32{ .state = s };
    }
    fn next(self: *Xorshift32) u32 {
        var x = self.state;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.state = x;
        return self.state;
    }
};

// Exported to WASM — LCG-based stdlib PRNG simulation
export fn benchStdRandom(iterations: u32, seed: u64) u64 {
    var state = seed;
    var sum: u64 = 0;
    var i: u32 = 0;
    while (i < iterations) : (i += 1) {
        state = state *% 6364136223846793005 +% 1442695040888963407;
        sum ^= @as(u32, @truncate(state >> 32));
    }
    return sum;
}

// Exported to WASM — custom Xorshift32 PRNG
export fn benchCustomPRNG(iterations: u32, seed: u64) u64 {
    var prng = Xorshift32.init(seed);
    var sum: u64 = 0;
    var i: u32 = 0;
    while (i < iterations) : (i += 1) {
        sum ^= prng.next();
    }
    return sum;
}

// Exported to WASM — BLAKE3(seed || nonce) via std.crypto.hash.Blake3
export fn benchBlake3Seeded(iterations: u32) u64 {
    var key: [32]u8 = .{0} ** 32;
    var buf: [40]u8 = undefined;
    @memcpy(buf[0..32], &key);
    var out: [8]u8 = undefined;
    var sum: u64 = 0;
    var i: u32 = 0;
    while (i < iterations) : (i += 1) {
        std.mem.writeInt(u64, buf[32..40], i, .little);
        std.crypto.hash.Blake3.hash(buf[0..], &out, .{});
        sum ^= std.mem.readInt(u64, &out, .little);
    }
    return sum;
}

pub fn main() void {}
