#!/usr/bin/env bash
set -euo pipefail
log="$RUNNER_TEMP/launch.log"
export BICONE_SMOKE_TEST=1
build/macos/Build/Products/Release/BiCone.app/Contents/MacOS/BiCone > "$log" 2>&1 &
pid=$!
trap 'kill "$pid" || true' EXIT
for i in {1..45}; do
  sleep 1
  if ! kill -0 "$pid"; then break; fi
  if grep -Fq 'BiCone first frame ready' "$log"; then
    sleep 3
    kill -0 "$pid"
    echo "BiCone first frame ready on $(uname -m)"
    exit 0
  fi
done
echo "BiCone did not render its first frame within 45 seconds."
grep -Ei 'error|exception|denied|fatal|^#' "$log" | head -35 || true
exit 1
