#!/bin/bash
#SBATCH --job-name=grp-702-render
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=72GB
#SBATCH --time=06:30:00
#SBATCH --output=logs/grp-702-render-%j.log
# Render example8 from store-702 with lib-702. Nothing is fitted: the shim
# answers every fit call from the store. The figures are not quantised,
# because the image has no magick.
set -euo pipefail
ROOT=/export/scratch/rfisher/grouping-structures/release-702
cd "$ROOT"
export GRP_STAN_CACHE="$ROOT/stan-cache-702/render"
source "$ROOT/jobs/common702.sh"
export BAYESNEC_QUANTISE_FIGURES=false
bash hpc/run.render
{
  echo "rendered with: $(head -1 "$GRP_LIB/.installed") (lib-702, bayesnec-src-702)"
  echo "store read: store-702 (see its BUILD)"
} >> "$ROOT/render/$GRP_STORE/STAMP"
