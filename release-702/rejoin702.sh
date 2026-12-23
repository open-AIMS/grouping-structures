#!/bin/bash
# Refit the joint refit after an edit to example8's joint call, then render.
# Run from the study root on the cluster, with the edited .Rmd.orig already in
# bayesnec-src-702:
#
#   bash jobs/rejoin702.sh [kfold-combine job id]
#
# The joint call's key is computed from its text, so an edit to the call makes
# the stored refit unreachable and manifest.rds has to be rebuilt. The unit
# keys do not change, and the check against jobs/manifest-expected.csv confirms
# it before anything is fitted.
set -euo pipefail
cd /export/scratch/rfisher/grouping-structures/release-702
command -v sbatch > /dev/null 2>&1 || module load slurm 2>/dev/null || true
source jobs/common702.sh
grp_r analysis/build_manifest.R
cmp manifest.csv jobs/manifest-expected.csv || {
  echo "the unit keys have changed: the edit touched more than the joint call" >&2
  exit 1; }
J=$(sbatch --parsable jobs/joint702.sbatch)
dep="afterok:$J"
[ $# -ge 1 ] && dep="$dep:$1"
R=$(sbatch --parsable --dependency="$dep" jobs/render702.sbatch)
echo "joint refit: $J"
echo "render:      $R  (after $dep)"
