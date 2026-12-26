#!/bin/bash
#SBATCH --job-name=grp-702-joint
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=48GB
#SBATCH --time=08:00:00
#SBATCH --output=logs/grp-702-joint-%j.log
# Fit example8's refit_joint() call from the refitted fits_tox in store-702.
# Given keys, only those are run. Without keys, only the refit_joint() calls:
# refit702.sbatch fits the refit_failing() call in parallel; on these four
# cores it would refit each equation in turn.
set -euo pipefail
export GRP_STAN_CACHE=/export/scratch/rfisher/grouping-structures/release-702/stan-cache-702/joint
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
grp_check_bayesnec
keys=("$@")
if [ "${#keys[@]}" -eq 0 ]; then
  mapfile -t keys < <(awk -F, 'NR > 1 && $3 == "\"refit_joint\"" {
    gsub(/"/, "", $1); print $1 }' manifest_joint.csv)
fi
[ "${#keys[@]}" -gt 0 ] || { echo "no refit_joint() call in manifest_joint.csv" >&2; exit 1; }
grp_r analysis/run_joint.R "${keys[@]}"
echo "=== $(date -Is) store:"
ls -la "$STUDY/$GRP_STORE/"
{
  echo "bayesnec commit: $(head -1 "$LIB/.installed")"
  echo "bayesnec source: $SRC"
  echo "library: $LIB"
  echo "units: $STUDY/$GRP_UNITS, all fitted by this run"
  grep '^compendium commit' "$STUDY/PROVENANCE" || true
  echo "built: $(date -Is)"
} > "$STUDY/$GRP_STORE/BUILD"
