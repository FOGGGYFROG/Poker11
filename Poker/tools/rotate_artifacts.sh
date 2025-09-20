#!/usr/bin/env bash
set -euo pipefail

# Artifact rotation utility
# - Keeps only N latest checkpoints (ckpt_*.json)
# - Deletes logs older than X days (*.log, *.jsonl)
# - Removes blueprint artifacts larger than a size threshold and older than Y days
#
# Config via flags or env vars:
#   --ckpts-dir PATH           (env: CKPTS_DIR)
#   --logs-dir PATH            (env: LOGS_DIR)
#   --blueprints-dir PATH      (env: BLUEPRINTS_DIR)
#   --keep-ckpts N             (env: KEEP_CKPTS, default 8)
#   --logs-keep-days X         (env: LOGS_KEEP_DAYS, default 14)
#   --bp-min-size-gb S         (env: BP_MIN_SIZE_GB, default 2)
#   --bp-older-than-days Y     (env: BP_OLDER_THAN_DAYS, default 7)
#   --dry-run                  (env: DRY_RUN=1)
#
# Examples:
#   bash tools/rotate_artifacts.sh \
#     --ckpts-dir /home/lnvadm29/pokerbot/ckpts \
#     --logs-dir  /home/lnvadm29/pokerbot/logs \
#     --blueprints-dir /home/lnvadm29/pokerbot \
#     --keep-ckpts 8 --logs-keep-days 14 --bp-min-size-gb 2 --bp-older-than-days 7

CKPTS_DIR="${CKPTS_DIR:-}"
LOGS_DIR="${LOGS_DIR:-}"
BLUEPRINTS_DIR="${BLUEPRINTS_DIR:-}"
KEEP_CKPTS="${KEEP_CKPTS:-8}"
LOGS_KEEP_DAYS="${LOGS_KEEP_DAYS:-14}"
BP_MIN_SIZE_GB="${BP_MIN_SIZE_GB:-2}"
BP_OLDER_THAN_DAYS="${BP_OLDER_THAN_DAYS:-7}"
DRY_RUN="${DRY_RUN:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ckpts-dir) CKPTS_DIR="$2"; shift 2;;
    --logs-dir) LOGS_DIR="$2"; shift 2;;
    --blueprints-dir) BLUEPRINTS_DIR="$2"; shift 2;;
    --keep-ckpts) KEEP_CKPTS="$2"; shift 2;;
    --logs-keep-days) LOGS_KEEP_DAYS="$2"; shift 2;;
    --bp-min-size-gb) BP_MIN_SIZE_GB="$2"; shift 2;;
    --bp-older-than-days) BP_OLDER_THAN_DAYS="$2"; shift 2;;
    --dry-run) DRY_RUN=1; shift;;
    *) echo "Unknown flag: $1"; exit 1;;
  esac
done

echo "[rotate] keep_ckpts=$KEEP_CKPTS logs_keep_days=$LOGS_KEEP_DAYS bp_min_size_gb=$BP_MIN_SIZE_GB bp_older_than_days=$BP_OLDER_THAN_DAYS dry_run=$DRY_RUN"

delete_file() {
  local f="$1"
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "[dry-run] rm -f -- $f"
  else
    rm -f -- "$f" || true
    echo "[deleted] $f"
  fi
}

# 1) Rotate checkpoints: keep only N most recent ckpt_*.json
if [[ -n "$CKPTS_DIR" && -d "$CKPTS_DIR" ]]; then
  echo "[rotate] Checkpoints in $CKPTS_DIR (keep $KEEP_CKPTS)"
  # shellcheck disable=SC2012
  mapfile -t CKPTS < <(ls -1t "$CKPTS_DIR"/ckpt_*.json 2>/dev/null || true)
  if [[ ${#CKPTS[@]} -gt 0 ]]; then
    if [[ ${#CKPTS[@]} -le $KEEP_CKPTS ]]; then
      echo "[rotate] Nothing to delete (${#CKPTS[@]} <= $KEEP_CKPTS)"
    else
      for ((i=KEEP_CKPTS; i<${#CKPTS[@]}; i++)); do
        delete_file "${CKPTS[$i]}"
      done
    fi
  else
    echo "[rotate] No ckpt_*.json files found"
  fi
else
  if [[ -n "$CKPTS_DIR" ]]; then echo "[rotate] Skip checkpoints: dir not found $CKPTS_DIR"; fi
fi

# 2) Prune logs by age (*.log, *.jsonl)
if [[ -n "$LOGS_DIR" && -d "$LOGS_DIR" ]]; then
  echo "[rotate] Logs in $LOGS_DIR (older than $LOGS_KEEP_DAYS days)"
  mapfile -t OLD_LOGS < <(find "$LOGS_DIR" -type f \( -name "*.log" -o -name "*.jsonl" \) -mtime +"$LOGS_KEEP_DAYS" 2>/dev/null || true)
  for f in "${OLD_LOGS[@]:-}"; do
    [[ -n "$f" ]] && delete_file "$f"
  done
else
  if [[ -n "$LOGS_DIR" ]]; then echo "[rotate] Skip logs: dir not found $LOGS_DIR"; fi
fi

# 3) Remove large blueprint artifacts older than threshold
# Consider common blueprint/value artifacts: *.json, *.pt, *.npz
if [[ -z "$BLUEPRINTS_DIR" ]]; then
  # fallback: if not specified, try ckpts dir parent
  if [[ -n "$CKPTS_DIR" ]]; then BLUEPRINTS_DIR="$(dirname "$CKPTS_DIR")"; fi
fi

if [[ -n "$BLUEPRINTS_DIR" && -d "$BLUEPRINTS_DIR" ]]; then
  echo "[rotate] Blueprints in $BLUEPRINTS_DIR (> ${BP_MIN_SIZE_GB}GB and older than ${BP_OLDER_THAN_DAYS}d)"
  local_limit="${BP_MIN_SIZE_GB}G"
  mapfile -t OLD_BP < <(find "$BLUEPRINTS_DIR" -type f \( -name "*.json" -o -name "*.pt" -o -name "*.npz" \) \
    -size +"$local_limit" -mtime +"$BP_OLDER_THAN_DAYS" 2>/dev/null || true)
  for f in "${OLD_BP[@]:-}"; do
    [[ -n "$f" ]] && delete_file "$f"
  done
else
  if [[ -n "$BLUEPRINTS_DIR" ]]; then echo "[rotate] Skip blueprints: dir not found $BLUEPRINTS_DIR"; fi
fi

echo "[rotate] Done"


