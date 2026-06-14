#!/usr/bin/env bash
set -euo pipefail

NO_BUILD=false
for arg in "$@"; do
  case "$arg" in
    --no-build) NO_BUILD=true ;;
    --help|-h)
      echo "Usage: $0 [--no-build]"
      echo "  --no-build    Skip compilation, only run native benchmarks"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg"
      echo "Usage: $0 [--no-build]"
      exit 1
      ;;
  esac
done

BOLD=$(tput bold)
NORMAL=$(tput sgr0)
GREEN=$(tput setaf 2)
CYAN=$(tput setaf 6)
YELLOW=$(tput setaf 3)

section() {
    echo
    echo "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NORMAL}"
    echo "${BOLD}${CYAN}  $1${NORMAL}"
    echo "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NORMAL}"
}

summary_line() {
    printf "${BOLD}%-12s${NORMAL} %-10s  %-10s  %-10s\n" "$1" "$2" "$3" "$4"
}

if ! $NO_BUILD; then
  section "Building benchmarks"

echo "  ${YELLOW}TypeScript (Node.js)...${NORMAL}"
npx tsc --pretty false 2>&1 | sed 's/^/    /'
echo "  ${GREEN}✓ TypeScript compiled${NORMAL}"

echo "  ${YELLOW}Zig (native)...${NORMAL}"
zig build-exe src/random.zig -O ReleaseFast -femit-bin=out/random.zig.out 2>&1 | sed 's/^/    /'
echo "  ${GREEN}✓ Zig native compiled${NORMAL}"

echo "  ${YELLOW}Nim (native)...${NORMAL}"
nim compile -d:release --passC:-O3 --passL:-O3 --out:out/random.nim.out src/random.nim 2>&1 | tail -1 | sed 's/^/    /'
echo "  ${GREEN}✓ Nim native compiled${NORMAL}"

echo "  ${YELLOW}Zig (WASM)...${NORMAL}"
zig build-exe src/random_wasm.zig -target wasm32-freestanding -O ReleaseFast -femit-bin=public/random_zig.wasm --export=benchStdRandom --export=benchCustomPRNG --export=benchBlake3Seeded 2>&1 | sed 's/^/    /'
echo "  ${GREEN}✓ Zig WASM compiled${NORMAL}"

echo "  ${YELLOW}Nim (WASM)...${NORMAL}"
nim compile --os:any --cpu:wasm32 -d:emscripten -d:release --gcc.exe:emcc --gcc.linkerexe:emcc --passC:-O3 --passL:-O3 --passL:"-sEXPORTED_FUNCTIONS=_benchStdRandom,_benchCustomPRNG,_benchBlake3Seeded" --out:public/random_nim.js src/random_wasm.nim 2>&1 | tail -1 | sed 's/^/    /'
echo "  ${GREEN}✓ Nim WASM compiled${NORMAL}"

echo "  ${YELLOW}Web assets...${NORMAL}"
cp src/html/index.html public/index.html
cp src/html/favicon.png public/favicon.png
cp src/html/random.js public/random.js
rm -rf public/tests && cp -r src/html/tests public/tests
echo "  ${GREEN}✓ Web assets copied${NORMAL}"

section "Running benchmarks (10M iterations each — this may take a while)"
else
  section "Running benchmarks (10M iterations each — this may take a while)"
fi

summary_line "Language" "stdRandom" "customPRNG" "blake3Seed"
echo "${BOLD}──────────────────────────────────────────────────────────────${NORMAL}"

run_bench() {
    local name=$1
    local cmd=$2
    local result
    result=$($cmd 2>/dev/null)
    local std custom blake3
    std=$(echo "$result" | sed -n '1s/.*\s\([0-9.]*ms\)/\1/p')
    custom=$(echo "$result" | sed -n '2s/.*\s\([0-9.]*ms\)/\1/p')
    blake3=$(echo "$result" | sed -n '3s/.*\s\([0-9.]*ms\)/\1/p')
    [ -z "$std" ] && std=$(echo "$result" | sed -n '1p')
    [ -z "$custom" ] && custom=$(echo "$result" | sed -n '2p')
    [ -z "$blake3" ] && blake3=$(echo "$result" | sed -n '3p')
    printf "%-12s %-10s  %-10s  %-10s\n" "$name" "$std" "$custom" "$blake3"
}

echo "  ${YELLOW}Running JavaScript (Node.js)...${NORMAL}"
run_bench "Node.js" "node out/random.js"

echo "  ${YELLOW}Running Zig...${NORMAL}"
run_bench "Zig" "./out/random.zig.out"

echo "  ${YELLOW}Running Nim...${NORMAL}"
run_bench "Nim" "./out/random.nim.out"

echo "  ${YELLOW}Running Zig WASM (Node.js)...${NORMAL}"
run_bench "Zig (WASM)" "node bench_wasm.mjs zig"

echo "  ${YELLOW}Running Nim WASM (Node.js)...${NORMAL}"
run_bench "Nim (WASM)" "node bench_wasm.mjs nim"

section "Done"

echo
echo "To run WASM benchmarks in browser:"
echo "  basic-http-server public/"
echo "  Then open http://localhost:4000"
echo
echo "To run WASM module tests in browser:"
echo "  Open http://localhost:4000/tests/"

echo
echo "To run Node.js WASM unit tests:"
echo "  npm test"
