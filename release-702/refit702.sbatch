#!/bin/bash
#SBATCH --job-name=grp-702-refit
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=64
#SBATCH --mem=300GB
#SBATCH --time=12:00:00
#SBATCH --output=logs/grp-702-refit-%j.log
# Fit example8's refit_failing() call from the fits_tox in store-702. The two
# levels are refitted at once, and up to eight equations within each, with four
# chains apiece: 2 x 8 x 4 = 64 cores. Each forked worker holds a level's set
# or a refit of its own, so the memory is several times the sequential job's.
set -euo pipefail
ROOT=/export/scratch/rfisher/grouping-structures/release-702
export GRP_STAN_CACHE="$ROOT/stan-cache-702/refit"
export GRP_REFIT_WORKERS=2x8 GRP_REFIT_CORES=4
source "$ROOT/jobs/common702.sh"
grp_check_bayesnec
key=$(awk -F, 'NR > 1 && $3 == "\"refit_failing\"" { gsub(/"/, "", $1); print $1 }' \
  manifest_joint.csv)
[ "$(echo "$key" | wc -w)" -eq 1 ] || {
  echo "manifest_joint.csv does not name one refit_failing() call: '$key'" >&2; exit 1; }
grp_r analysis/run_joint.R "$key"
echo "=== $(date -Is) store:"
ls -la "$STUDY/$GRP_STORE/"
