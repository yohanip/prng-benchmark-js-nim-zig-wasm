#!/usr/bin/env bash
set -euo pipefail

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
    printf "${BOLD}%-12s${NORMAL} %-8s  %-8s  %-8s\n" "$1" "$2" "$3" "$4"
}

section "Building benchmarks"

echo "  ${YELLOW}TypeScript...${NORMAL}"
npx tsc --pretty false 2>&1 | sed 's/^/    /'
echo "  ${GREEN}✓ TypeScript compiled${NORMAL}"

echo "  ${YELLOW}Zig...${NORMAL}"
zig build-exe src/random.zig -femit-bin=out/random.zig.out 2>&1 | sed 's/^/    /'
echo "  ${GREEN}✓ Zig compiled${NORMAL}"

echo "  ${YELLOW}Nim...${NORMAL}"
nim compile -d:release --out:out/random.nim.out src/random.nim 2>&1 | tail -1 | sed 's/^/    /'
echo "  ${GREEN}✓ Nim compiled${NORMAL}"

section "Running benchmarks (10M iterations each — this may take a while)"

summary_line "Language" "stdRandom" "customPRNG" "blake3Seed"
echo "${BOLD}──────────────────────────────────────────────────────${NORMAL}"

run_bench() {
    local name=$1
    local cmd=$2
    local result
    result=$($cmd 2>/dev/null)
    read -r std custom blake3 <<< "$(echo "$result" | tr '\n' ' ')"
    printf "%-12s %-8s  %-8s  %-8s\n" "$name" "${std}ms" "${custom}ms" "${blake3}ms"
}

echo "  ${YELLOW}Running JavaScript (Node.js)...${NORMAL}"
run_bench "Node.js" "node out/random.js"

echo "  ${YELLOW}Running Zig...${NORMAL}"
run_bench "Zig" "./out/random.zig.out"

echo "  ${YELLOW}Running Nim...${NORMAL}"
run_bench "Nim" "./out/random.nim.out"

section "Done"
