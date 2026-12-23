#!/bin/bash
#SBATCH --job-name=grp-702-kfold-combine
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem=24GB
#SBATCH --time=01:00:00
#SBATCH --output=logs/grp-702-kfold-combine-%j.log
# Combines the zinc folds and writes dilution-term-kfold.rds into store-702.
set -euo pipefail
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
grp_r analysis/dilution_kfold_combine.R "$GRP_STORE" Zn
