#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")" && pwd)"
VENV_DIR="$PROJECT_ROOT/pokerbot_venv"

if [ ! -d "$VENV_DIR" ]; then
  python3 -m venv "$VENV_DIR"
fi
source "$VENV_DIR/bin/activate"
python -m pip install --upgrade pip
if [ -f "$PROJECT_ROOT/requirements.lock.txt" ]; then
  echo "Using lockfile: requirements.lock.txt"
  pip install -r "$PROJECT_ROOT/requirements.lock.txt"
else
  echo "Lockfile not found. Installing from requirements.txt and generating lock."
  pip install -r "$PROJECT_ROOT/requirements.txt"
  pip freeze > "$PROJECT_ROOT/requirements.lock.txt"
fi

# Defaults: moderate final evals and exploitability, resolver enhancements on
PYTHON="$VENV_DIR/bin/python"

CMD="$PYTHON $PROJECT_ROOT/11.py auto_pluribus \
  --episodes 500000 \
  --hole-k 512 \
  --board-k 256 \
  --abs-iters 25 \
  --value-epochs 15 \
  --value-batch 8192 \
  --value-lr 3e-4 \
  --iterations 200000 \
  --num-workers $(python -c 'import os;print(max(1,os.cpu_count() or 1))') \
  --eval-hands 5000 \
  --h2h-hands 10000 \
  --h2h-resolve-iters 800 \
  --h2h-resolve-depth 5 \
  --resolve-determs 12 \
  --resolve-warmstart 80 \
  --hole-eval-samples 2000 \
  --kl-alpha 0.2 \
  --final-hands 20000 \
  --final-resolve-iters 1000 \
  --final-resolve-depth 6 \
  --expl-samples 50000 \
  --expl-depth-cap 6"

echo "Running: $CMD"
eval $CMD

# ---- Final metrics block ----
FINALS_DIR="$PROJECT_ROOT/logs/finals"
mkdir -p "$FINALS_DIR"
TS="$(date +%F_%H%M%S)"

BP_PATH="$PROJECT_ROOT/blueprint_dist.json"
VAL_PATH="$PROJECT_ROOT/value_dp.pt"
ABS_PATH="$PROJECT_ROOT/abs_big.npz"

FINAL_HANDS=20000
EXPL_SAMPLES=50000
DEPTH_CAP=6
FINAL_RESOLVE_ITERS=1000
FINAL_RESOLVE_DEPTH=6
# H2H vs all milestone blueprints if provided via MILESTONES_GLOB
if [ -n "${MILESTONES_GLOB:-}" ]; then
  echo "[finals] Evaluate H2H vs milestones: $MILESTONES_GLOB"
  # shellcheck disable=SC2086
  $PYTHON "$PROJECT_ROOT/11.py" evaluate \
    --blueprint "$BP_PATH" \
    --value "$VAL_PATH" \
    --abstraction "$ABS_PATH" \
    --hands "$FINAL_HANDS" \
    --num-players 2 \
    --villain-milestones $MILESTONES_GLOB \
    --h2h-resolve-iters "$FINAL_RESOLVE_ITERS" \
    --h2h-resolve-depth "$FINAL_RESOLVE_DEPTH" \
    --resolve-determs 12 \
    --resolve-warmstart 80 \
    --kl-alpha 0.2 \
    --resolve-parallel \
    --posterior-from-blueprint \
    > "$FINALS_DIR/h2h_milestones_${TS}.json"
fi

if [ "$FINAL_HANDS" -le 0 ] || [ "$EXPL_SAMPLES" -le 0 ] || [ "$DEPTH_CAP" -le 0 ]; then
  echo "[finals] Invalid params (must be >0): hands=$FINAL_HANDS expl_samples=$EXPL_SAMPLES depth_cap=$DEPTH_CAP" >&2
  exit 1
fi

echo "[finals] Evaluate vs random"
$PYTHON "$PROJECT_ROOT/11.py" evaluate \
  --blueprint "$BP_PATH" \
  --value "$VAL_PATH" \
  --abstraction "$ABS_PATH" \
  --baseline random \
  --hands "$FINAL_HANDS" \
  --num-players 6 \
  --resolve-determs 12 \
  --resolve-warmstart 80 \
  --kl-alpha 0.2 \
  --resolve-parallel \
  --posterior-from-blueprint \
  > "$FINALS_DIR/random_${TS}.json"

echo "[finals] Evaluate vs tight"
$PYTHON "$PROJECT_ROOT/11.py" evaluate \
  --blueprint "$BP_PATH" \
  --value "$VAL_PATH" \
  --abstraction "$ABS_PATH" \
  --baseline tight \
  --hands "$FINAL_HANDS" \
  --num-players 6 \
  --resolve-determs 12 \
  --resolve-warmstart 80 \
  --kl-alpha 0.2 \
  --resolve-parallel \
  --posterior-from-blueprint \
  > "$FINALS_DIR/tight_${TS}.json"

# Optional H2H vs opponent blueprint if provided (export OPP_BLUEPRINT=/path/opp.json)
if [ -n "${OPP_BLUEPRINT:-}" ] && [ -f "$OPP_BLUEPRINT" ]; then
  echo "[finals] Evaluate H2H vs $OPP_BLUEPRINT"
  $PYTHON "$PROJECT_ROOT/11.py" evaluate \
    --blueprint "$BP_PATH" \
    --value "$VAL_PATH" \
    --abstraction "$ABS_PATH" \
    --hands "$FINAL_HANDS" \
    --num-players 2 \
    --opp-blueprint "$OPP_BLUEPRINT" \
    --h2h-resolve-iters "$FINAL_RESOLVE_ITERS" \
    --h2h-resolve-depth "$FINAL_RESOLVE_DEPTH" \
    --resolve-determs 12 \
    --resolve-warmstart 80 \
    --kl-alpha 0.2 \
    --resolve-parallel \
    --posterior-from-blueprint \
    > "$FINALS_DIR/h2h_${TS}.json"
fi

echo "[finals] Exploitability (strict BR)"
$PYTHON "$PROJECT_ROOT/11.py" exploitability_strict \
  --blueprint "$BP_PATH" \
  --value "$VAL_PATH" \
  --samples "$EXPL_SAMPLES" \
  --num-players 6 \
  --depth-cap "$DEPTH_CAP" \
  --resolve-iters "$FINAL_RESOLVE_ITERS" \
  --resolve-depth "$FINAL_RESOLVE_DEPTH" \
  > "$FINALS_DIR/exploit_${TS}.json"

