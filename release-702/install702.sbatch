#!/bin/bash
#SBATCH --job-name=grp-702-install
#SBATCH --partition=cpuq
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=16GB
#SBATCH --time=00:45:00
#SBATCH --output=logs/grp-702-install-%j.log
# Install the pinned bayesnec into lib-702, build the manifest against its
# example8.Rmd.orig, check the keys, and run the identity check. The units
# arrays wait on this job, so nothing is fitted at scale unless all four pass.
set -euo pipefail
export GRP_STAN_CACHE=/export/scratch/rfisher/grouping-structures/release-702/stan-cache-702/identity
source /export/scratch/rfisher/grouping-structures/release-702/jobs/common702.sh
want=$(sed -n 's/^commit: //p' hpc/bayesnec.lock)
[ -d "$SRC" ] || { echo "no bayesnec source at $SRC" >&2; exit 1; }
[ "$(cat "$SRC/COMMIT")" = "$want" ] || {
  echo "$SRC is $(cat "$SRC/COMMIT"), hpc/bayesnec.lock pins $want" >&2; exit 1; }
echo "=== $(date -Is) installing $want into $LIB"
rm -rf "$LIB"; mkdir -p "$LIB"
singularity exec -B "$STUDY":"$STUDY" --pwd "$SRC" "${RENV[@]}" "$SIF" \
  R CMD INSTALL --library="$LIB" .
grp_check_bayesnec
echo "=== $(date -Is) building the manifest"
grp_r analysis/build_manifest.R "$SRC/vignettes/articles/example8.Rmd.orig"
# submit702.sh sized the two units arrays from the manifest built locally.
cmp manifest.csv jobs/manifest-expected.csv || {
  echo "the manifest differs from jobs/manifest-expected.csv" >&2; exit 1; }
echo "=== $(date -Is) checking that the shim asks for the manifest's keys"
grp_r analysis/check_keys.R
echo "=== $(date -Is) identity check"
grp_r jobs/identity702.R check-702
{ echo "$want"; date -Is; } > "$LIB/.installed"
echo "=== $(date -Is) ready: $(tail -n +2 manifest.csv | wc -l) units"
