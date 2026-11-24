#!/usr/bin/env bash
# Runs the whole benchmark of ONE role configuration (A, B or C) and analyzes it.
#
#   ./experiment/run-rotation.sh A            # rebuilds the network for configuration A, then benchmarks it
#   ./experiment/run-rotation.sh A --keep     # benchmarks the network as it is (already in configuration A)
#   REPS=3 ./experiment/run-rotation.sh B
#
# Configuration = which device plays emergency / hospital / audit (see network/multi-org/inventory.env):
#   A: emergency=pi3 hospital=pi5 audit=mac     B: pi5 / mac / pi3     C: mac / pi3 / pi5
# Each operation exercises one role (insert->emergency, update->hospital, read->audit), so across A, B and C every
# device is measured in every role. Results go to results/rotation-<config>/.
#
# Needs: MODE=distributed set up (inventory.env, hosts applied once, the Pis on and reachable), the Mac awake.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="$(cd "$HERE/.." && pwd)"
NET="$WS/../network/multi-org/network.sh"

CONFIG="${1:-}"; KEEP="${2:-}"
case "$CONFIG" in A|B|C) ;; *) echo "usage: $0 A|B|C [--keep]"; exit 1 ;; esac

REPS="${REPS:-3}"
DURATION="${DURATION:-30}"
WORKERS="${WORKERS:-4}"
# Ladders reach well past the point where the slowest device saturated, because every device is measured in every
# role and the Mac or the Pi 5 can go far beyond the Pi 3. A ladder stops by itself once the system saturates.
WRITE_TPS="${WRITE_TPS:-2 5 10 20 40 60 100 150}"
READ_TPS="${READ_TPS:-10 50 100 200 400 800}"
MIXED_TPS="${MIXED_TPS:-5 20 40 60 100 150}"
# The mixed workload is optional (RUN_MIXED=1): the per-operation ladders already give each device's capacity in each role.
RUN_MIXED="${RUN_MIXED:-0}"
NAME="rotation-$CONFIG"

export MODE=distributed
if [ "$KEEP" != "--keep" ]; then
  echo "[$(date +%H:%M:%S)] building configuration $CONFIG (takes ~15-25 minutes: the Pi compiles the chaincode)"
  "$NET" rotate "$CONFIG" || { echo "rotate failed"; exit 1; }
else
  echo "[$(date +%H:%M:%S)] keeping the running network; make sure it is configuration $CONFIG"
  "$NET" config
fi

run() { "$HERE/run-experiment.sh" --ops "$1" --tps "$2" --duration "$DURATION" --reps "$REPS" --workers "$WORKERS" --name "$NAME"; }

echo "[$(date +%H:%M:%S)] writes: insert (emergency) and update (hospital)"
run "insert update" "$WRITE_TPS" || echo "writes ended with an error"
echo "[$(date +%H:%M:%S)] reads: read (audit)"
run "read" "$READ_TPS" || echo "reads ended with an error"
if [ "$RUN_MIXED" = "1" ]; then
  echo "[$(date +%H:%M:%S)] mixed workload (the three roles at once)"
  run "mixed" "$MIXED_TPS" || echo "mixed ended with an error"
fi

echo "[$(date +%H:%M:%S)] configuration $CONFIG finished: $WS/results/$NAME"
