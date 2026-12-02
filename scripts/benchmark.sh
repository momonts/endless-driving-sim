#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
binary=${BENCHMARK_BIN:-"$root/dist/qa/EndlessDriving.x86_64"}
output="${BENCHMARK_OUTPUT:-"$root/benchmarks/results"}"
mkdir -p "$output"
if [[ $# -eq 0 ]]; then
  set -- empty city city-30 city-50 highway rain night mirrors-off mirrors-on
fi
for scenario in "$@"; do
  [[ $scenario =~ ^[a-z0-9-]+$ ]]
  log="$output/${scenario}-${BENCHMARK_RESOLUTION:-2}-${BENCHMARK_RUN:-1}.log"
  timeout -k 3 90 "$binary" --audio-driver Dummy -- --benchmark \
    --automated --scenario="$scenario" --resolution-index="${BENCHMARK_RESOLUTION:-2}" \
    --warmup="${BENCHMARK_WARMUP:-5}" --seconds="${BENCHMARK_SECONDS:-6}" > "$log" 2>&1
  rg '^\{"adapter"' "$log"
  if rg -n 'SCRIPT ERROR:|^ERROR:' "$log"; then
    exit 1
  fi
done
