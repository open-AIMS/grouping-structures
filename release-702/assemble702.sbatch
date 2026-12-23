#!/bin/bash
#SBATCH --job-name=grp-702-assemble
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=32GB
#SBATCH --time=04:00:00
#SBATCH --output=logs/grp-702-assemble-%j.log
# Assemble the calls whose keys are given into store-702.
#   sbatch jobs/assemble702.sbatch <key> ...
set -euo pipefail
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
grp_check_bayesnec
grp_r analysis/assemble_store.R "$@"
echo "=== $(date -Is) store:"
ls -la "$STUDY/$GRP_STORE/"
