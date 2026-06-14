import { randomBytes } from 'node:crypto';
import { hashInto } from '@huggingface/blake3-jit';

class Xorshift32 {
    private state: number;

    constructor(seed: number) {
        this.state = seed >>> 0;
        if (this.state === 0) this.state = 1;
    }

    next(): number {
        let x = this.state;
        x ^= x << 13;
        x ^= x >>> 7;
        x ^= x << 17;
        this.state = x >>> 0;
        return this.state;
    }
}

function benchStdRandom(iterations: number): number {
    let sum = 0;
    const start = performance.now();
    for (let i = 0; i < iterations; i++) {
        sum ^= Math.floor(Math.random() * 0x100000000);
    }
    const end = performance.now();
    void sum;
    return end - start;
}

function benchCustomPRNG(iterations: number): number {
    const prng = new Xorshift32(12345);
    let sum = 0;
    const start = performance.now();
    for (let i = 0; i < iterations; i++) {
        sum ^= prng.next();
    }
    const end = performance.now();
    void sum;
    return end - start;
}

function benchBlake3Seeded(iterations: number): number {
    const seed = randomBytes(32);
    const buf = Buffer.alloc(40);
    seed.copy(buf, 0);
    const out = Buffer.alloc(8);
    let sum = 0n;
    const start = performance.now();
    for (let i = 0; i < iterations; i++) {
        buf.writeBigUInt64LE(BigInt(i), 32);
        hashInto(buf, out, 8);
        sum ^= out.readBigUInt64LE();
    }
    const end = performance.now();
    void sum;
    return end - start;
}

const iterations = 10_000_000;
const stdTime = benchStdRandom(iterations);
const customTime = benchCustomPRNG(iterations);
const blake3Time = benchBlake3Seeded(iterations);
console.log(`${stdTime.toFixed(2)}ms`);
console.log(`${customTime.toFixed(2)}ms`);
console.log(`${blake3Time.toFixed(2)}ms`);
