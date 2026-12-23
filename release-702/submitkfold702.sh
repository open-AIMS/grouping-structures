#!/bin/bash
# Submit the zinc arm of the leave-dilutions-out comparison and hold the render
# behind it. Run from the study root after submit702.sh:
#
#   bash jobs/submitkfold702.sh <render job id>
#
# Zinc is tasks 2, 4, 6 and 8 of the templates, and 11-20, 31-40, 51-60 and
# 71-80 of the folds; example8 reads only zinc. A zinc template took 1.7-2.5 h
# on 26 November.
set -euo pipefail
cd /export/scratch/rfisher/grouping-structures/release-702
render="${1:?give the render job id}"
deps=$(scontrol show job "$render" | sed -n 's/.*Dependency=\([^ ]*\).*/\1/p')
case "$deps" in afterok:*) ;; *) echo "render $render has dependency '$deps'" >&2; exit 1;; esac
T=$(sbatch --parsable --export=ALL,KFOLD_STEP=dilution_kfold_templates \
    --array=2,4,6,8 --time=04:00:00 jobs/kfold702.sbatch)
F=$(sbatch --parsable --export=ALL,KFOLD_STEP=dilution_kfold_folds \
    --dependency=afterok:"$T" --array=11-20,31-40,51-60,71-80 jobs/kfold702.sbatch)
C=$(sbatch --parsable --dependency=afterok:"$F" jobs/kfoldcombine702.sbatch)
# Keep the existing afterok jobs and add the combine.
old=$(echo "$deps" | sed -e 's/afterok://g' -e 's/(unfulfilled)//g' -e 's/(satisfied)//g' | tr ',' ':')
scontrol update jobid="$render" dependency="afterok:${old}:${C}"
cat <<TXT
templates (Zn):  $T
folds (Zn):      $F
combine:         $C
render $render now depends on: $(scontrol show job "$render" | sed -n 's/.*Dependency=\([^ ]*\).*/\1/p')
TXT
