#!/bin/bash
# Submit the fits_tox units and their assembly only: the joint refit waits for
# the screen, because the equation it fits comes from the refitted set.
set -euo pipefail
cd /export/scratch/rfisher/grouping-structures/release-702
command -v sbatch > /dev/null 2>&1 || module load slurm 2>/dev/null || true
mkdir -p logs
m=jobs/manifest-expected.csv
field() { tail -n +2 "$m" | tr -d '"' | awk -F, -v c="$1" -v t="$2" -v neg="$3" \
  '(neg == 0 && $3 == t) || (neg == 1 && $3 != t) {print $c}'; }
tox_tasks=$(field 1 fits_tox 0); other_tasks=$(field 1 fits_tox 1)
tox_key=$(field 2 fits_tox 0 | sort -u)
other_keys=$(field 2 fits_tox 1 | awk '!seen[$0]++' | tr '\n' ' ')
range() { local a b; a=$(echo "$1" | head -1); b=$(echo "$1" | tail -1)
  [ "$(echo "$1" | wc -l)" -eq $((b - a + 1)) ] || { echo "not contiguous" >&2; exit 1; }
  echo "$a-$b"; }
tox_range=$(range "$tox_tasks"); other_range=$(range "$other_tasks")
[ "$(echo "$tox_key" | wc -w)" -eq 1 ] || { echo "fits_tox has no single key" >&2; exit 1; }
I=$(sbatch --parsable jobs/install702.sbatch)
U2=$(sbatch --parsable --dependency=afterok:"$I" --array="$tox_range" --time=05:00:00 jobs/units702.sbatch)
U1=$(sbatch --parsable --dependency=afterok:"$I" --array="$other_range" --time=02:30:00 jobs/units702.sbatch)
A=$(sbatch --parsable --dependency=afterany:"$U2" --time=03:00:00 jobs/assemble702.sbatch "$tox_key")
B=$(sbatch --parsable --dependency=afterany:"$U1":"$A" --time=04:00:00 jobs/assemble702.sbatch $other_keys)
S=$(sbatch --parsable --dependency=afterok:"$A" jobs/screen702.sbatch "$tox_key")
cat <<TXT
install + gate:      $I
units, fits_tox:     $U2  (tasks $tox_range, key $tox_key)
units, other calls:  $U1  (tasks $other_range)
assemble fits_tox:   $A
assemble the rest:   $B
screen fits_tox:     $S
TXT
