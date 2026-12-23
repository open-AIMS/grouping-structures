#!/bin/bash
#SBATCH --job-name=grp-702-kfold
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=16GB
#SBATCH --time=03:30:00
#SBATCH --output=logs/grp-702-kfold-%A_%a.log
# The leave-dilutions-out comparison that example8 reads. KFOLD_STEP names the
# script: dilution_kfold_templates or dilution_kfold_folds. submitkfold702.sh
# submits the zinc tasks of each.
set -euo pipefail
: "${KFOLD_STEP:?set KFOLD_STEP}"
export GRP_STAN_CACHE="/export/scratch/rfisher/grouping-structures/release-702/stan-cache-702/${KFOLD_STEP}-${SLURM_ARRAY_TASK_ID}"
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
[ -f "$LIB/.installed" ] || {
  echo "bayesnec is not installed in $LIB; run jobs/install702.sbatch" >&2; exit 1; }
grp_r "analysis/${KFOLD_STEP}.R" "$SLURM_ARRAY_TASK_ID"
