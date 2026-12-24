#!/bin/bash
#SBATCH --job-name=grp-702-joint
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=32GB
#SBATCH --time=24:00:00
#SBATCH --output=logs/grp-702-joint-%j.log
# Fit example8's refits of the fits_tox in store-702. Given keys, only those
# are run, so the refit_failing() call can be fitted before the equation the
# refit_joint() call names is read off the refitted set.
# refit_failing() refits each equation in turn, so the walltime covers 11
# refits at 1.6 times their first length.
set -euo pipefail
export GRP_STAN_CACHE=/export/scratch/rfisher/grouping-structures/release-702/stan-cache-702/joint
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
grp_check_bayesnec
grp_r analysis/run_joint.R "$@"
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
