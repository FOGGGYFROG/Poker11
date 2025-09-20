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

# Limit extraneous BLAS/OMP threads for stable multi-proc perf
export OMP_NUM_THREADS=1
export OPENBLAS_NUM_THREADS=1
export MKL_NUM_THREADS=1
export VECLIB_MAXIMUM_THREADS=1
export NUMEXPR_NUM_THREADS=1

PYTHON="$VENV_DIR/bin/python"

# Example: distributed MCCFR with checkpointing and auto-clean
CKPTS="$PROJECT_ROOT/ckpts"
mkdir -p "$CKPTS"

$PYTHON "$PROJECT_ROOT/11.py" train_blueprint_dist \
  --iterations 500000 \
  --num-players 6 \
  --num-workers $(python -c 'import os;print(max(1,os.cpu_count() or 1))') \
  --save "$PROJECT_ROOT/blueprint_dist.json" \
  --save-sum "$PROJECT_ROOT/blueprint_sums.json" \
  --abstraction "$PROJECT_ROOT/abs.npz" \
  --use-abstraction \
  --dynamic-abstraction \
  --chunk 20000 \
  --checkpoint-dir "$CKPTS" \
  --ckpt-keep-every 100000 \
  --ckpt-max-gb 5 \
  --eval-every-chunk \
  --eval-hands 2000 \
  --eval-baseline random \
  --resolve-determs 12 \
  --resolve-warmstart 80 \
  --hole-eval-samples 2000 \
  --kl-alpha 0.2 \
  --resolve-parallel \
  --posterior-from-blueprint

echo "Training finished. Blueprint at $PROJECT_ROOT/blueprint_dist.json"

