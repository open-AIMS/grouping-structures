#!/bin/bash
#SBATCH --job-name=grp-702-units
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=12GB
#SBATCH --time=05:00:00
#SBATCH --output=logs/grp-702-units-%A_%a.log
# One unit per array task. submit702.sh submits two arrays from this script,
# the grouped fit's units and the others, each with its own time limit.
set -euo pipefail
export GRP_STAN_CACHE="/export/scratch/rfisher/grouping-structures/release-702/stan-cache-702/task-${SLURM_ARRAY_TASK_ID}"
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
[ -f "$LIB/.installed" ] || {
  echo "bayesnec is not installed in $LIB; run jobs/install702.sbatch" >&2; exit 1; }
grp_r analysis/run_unit.R "$SLURM_ARRAY_TASK_ID"
