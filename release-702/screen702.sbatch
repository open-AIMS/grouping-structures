#!/bin/bash
#SBATCH --job-name=grp-702-screen
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem=24GB
#SBATCH --time=00:40:00
#SBATCH --output=logs/grp-702-screen-%j.log
set -euo pipefail
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
grp_r jobs/screen702.R "$@"
