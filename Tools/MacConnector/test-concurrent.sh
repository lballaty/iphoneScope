#!/bin/zsh
# File: Tools/MacConnector/test-concurrent.sh
# Description: Start two independent MacConnector suites. Both must finish on their own Bonjour service.
# Author: Libor Ballaty <liborballaty@gmail.com>, with GPT-6 (iphonescope worker-72014b)
# Created: 2026-12-27
set -eu
cd "${0:A:h:h:h}"
logs=$(mktemp -d /tmp/justscope-concurrent-XXXXXX)
echo "Concurrent check logs: $logs"
zsh Tools/run-mac-checks.sh MacConnector > "$logs/one" 2>&1 &
first=$!
zsh Tools/run-mac-checks.sh MacConnector > "$logs/two" 2>&1 &
second=$!
failed=0
wait "$first" || failed=1
wait "$second" || failed=1
for run in one two; do
    cat "$logs/$run"
    grep -q '^PASS MacConnector$' "$logs/$run" || failed=1
    out=$(sed -n 's/^Mac checks: .*output //p' "$logs/$run")
    [[ -s "$out/MacConnector.log" ]] || { echo "Missing suite log: $run"; exit 1; }
    grep '^Test camera ' "$out/MacConnector.log" | tee "$logs/$run-lock"
    grep '^Test camera acquired:' "$logs/$run-lock" | awk '{print $NF}' >> "$logs/services"
done
[[ $failed == 0 && $(sort -u "$logs/services" | wc -l) -eq 2 ]] || { echo "FAIL concurrent MacConnector"; exit 1; }
echo "PASS concurrent MacConnector: both suites passed with distinct Bonjour types"
