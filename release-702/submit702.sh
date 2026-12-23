#!/bin/bash
# Submit the 702 re-run as one chain, from the study root on the cluster:
#
#   cd /export/scratch/rfisher/grouping-structures/release-702 && bash jobs/submit702.sh
#
# install, key check and identity check
#   -> units of fits_tox (the longest)  -> assembly of fits_tox -> joint refit
#   -> units of the other calls         -> assembly of the other calls
#   -> render, behind the joint refit and both assemblies
#
# fits_tox is assembled on its own so that the joint refit, the longest step,
# starts as soon as its units are done. The two assemblies run one after the
# other because each rewrites index.csv.
set -euo pipefail
cd /export/scratch/rfisher/grouping-structures/release-702
command -v sbatch > /dev/null 2>&1 || module load slurm 2>/dev/null || true
mkdir -p logs

m=jobs/manifest-expected.csv
# Columns: task, key, target, fn, expr_index, level, model.
field() { tail -n +2 "$m" | tr -d '"' | awk -F, -v c="$1" -v t="$2" -v neg="$3" \
  '(neg == 0 && $3 == t) || (neg == 1 && $3 != t) {print $c}'; }
tox_tasks=$(field 1 fits_tox 0); other_tasks=$(field 1 fits_tox 1)
tox_key=$(field 2 fits_tox 0 | sort -u)
other_keys=$(field 2 fits_tox 1 | awk '!seen[$0]++' | tr '\n' ' ')
range() { local a b; a=$(echo "$1" | head -1); b=$(echo "$1" | tail -1)
  [ "$(echo "$1" | wc -l)" -eq $((b - a + 1)) ] || {
    echo "tasks $a-$b are not contiguous" >&2; exit 1; }
  echo "$a-$b"; }
tox_range=$(range "$tox_tasks"); other_range=$(range "$other_tasks")
[ "$(echo "$tox_key" | wc -w)" -eq 1 ] || { echo "fits_tox has no single key" >&2; exit 1; }

I=$(sbatch --parsable jobs/install702.sbatch)
U2=$(sbatch --parsable --dependency=afterok:"$I" --array="$tox_range" \
     --time=05:00:00 jobs/units702.sbatch)
U1=$(sbatch --parsable --dependency=afterok:"$I" --array="$other_range" \
     --time=02:30:00 jobs/units702.sbatch)
# afterany: run_unit.R records a failed equation and exits zero, and
# assemble_store.R refuses a call that is short a unit.
A=$(sbatch --parsable --dependency=afterany:"$U2" --time=03:00:00 \
    jobs/assemble702.sbatch "$tox_key")
B=$(sbatch --parsable --dependency=afterany:"$U1":"$A" --time=04:00:00 \
    jobs/assemble702.sbatch $other_keys)
J=$(sbatch --parsable --dependency=afterok:"$A" jobs/joint702.sbatch)
R=$(sbatch --parsable --dependency=afterok:"$J":"$B" jobs/render702.sbatch)
cat <<TXT
install + gate:      $I
units, fits_tox:     $U2  (tasks $tox_range)
units, other calls:  $U1  (tasks $other_range)
assemble fits_tox:   $A  ($tox_key)
assemble the rest:   $B  ($other_keys)
joint refit:         $J
render:              $R
TXT
