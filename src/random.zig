const std = @import("std");
const Io = std.Io;
const Blake3 = std.crypto.hash.Blake3;

// Generic Xorshift64 — instantiated at comptime for flexibility
fn Xorshift64(comptime T: type) type {
    return struct {
        state: T,

        const Self = @This();

        fn init(seed: T) Self {
            return Self{ .state = if (seed == 0) 1 else seed };
        }

        fn next(self: *Self) T {
            var x = self.state;
            x ^= x << 13;
            x ^= x >> 7;
            x ^= x << 17;
            self.state = x;
            return x;
        }
    };
}

// Benchmark 1: stdlib PRNG via std.Random.DefaultPrng
fn benchStdRandom(iterations: u64, seed: u64, io: Io) f64 {
    var prng = std.Random.DefaultPrng.init(seed);
    const r = prng.random();
    var sum: u64 = 0;
    const start = Io.Clock.awake.now(io).nanoseconds;
    for (0..iterations) |_| {
        sum +%= r.int(u64);
    }
    const t_end = Io.Clock.awake.now(io).nanoseconds;
    std.mem.doNotOptimizeAway(sum);
    return @as(f64, @floatFromInt(t_end - start)) / 1_000_000.0;
}

// Benchmark 2: custom Xorshift64 PRNG
fn benchCustomPRNG(iterations: u64, seed: u64, io: Io) f64 {
    var prng = Xorshift64(u64).init(seed);
    var sum: u64 = 0;
    const start = Io.Clock.awake.now(io).nanoseconds;
    for (0..iterations) |_| {
        sum +%= prng.next();
    }
    const t_end = Io.Clock.awake.now(io).nanoseconds;
    std.mem.doNotOptimizeAway(sum);
    return @as(f64, @floatFromInt(t_end - start)) / 1_000_000.0;
}

// Benchmark 3: BLAKE3(seed || nonce) via std.crypto.hash.Blake3
fn benchBlake3Seeded(iterations: u64, seed: u64, io: Io) f64 {
    var key: [32]u8 = undefined;
    for (&key, 0..) |*b, i| { b.* = @truncate(seed +% @as(u64, i)); }
    var buf: [40]u8 = undefined;
    @memcpy(buf[0..32], &key);
    var hash_out: [8]u8 = undefined;
    var sum: u64 = 0;
    const start = Io.Clock.awake.now(io).nanoseconds;
    for (0..iterations) |i| {
        std.mem.writeInt(u64, buf[32..40], @as(u64, @truncate(i)), .little);
        Blake3.hash(buf[0..], &hash_out, .{});
        sum ^= std.mem.readInt(u64, &hash_out, .little);
    }
    const t_end = Io.Clock.awake.now(io).nanoseconds;
    std.mem.doNotOptimizeAway(sum);
    return @as(f64, @floatFromInt(t_end - start)) / 1_000_000.0;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const iterations: u64 = 10_000_000;
    const seed: u64 = 12345;

    var buf: [256]u8 = undefined;
    var stdout_writer = Io.File.stdout().writer(io, &buf);
    const stdout = &stdout_writer.interface;

    try stdout.print("{d:.2}ms\n", .{benchStdRandom(iterations, seed, io)});
    try stdout.print("{d:.2}ms\n", .{benchCustomPRNG(iterations, seed, io)});
    try stdout.print("{d:.2}ms\n", .{benchBlake3Seeded(iterations, seed, io)});
    try stdout.flush();
}
