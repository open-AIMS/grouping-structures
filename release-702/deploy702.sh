#!/bin/bash
# Copy the 702 re-run to its own study root on the cluster. Submits nothing.
#
#   ./release-702/deploy702.sh        (from the repository root)
#
# Exports bayesnec at the commit hpc/bayesnec.lock pins, and copies this
# repository's code, the jobs in release-702/ and the locally built
# manifest.csv. The image is hard-linked from the shared study root, which
# leaves the shared file as it is.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=/dev/null
[ -f hpc/local.conf ] && . ./hpc/local.conf
: "${HOST:?HOST is not set; see hpc/local.conf.example}"
SHARED="/export/scratch/${HOST%%@*}/grouping-structures"
ROOT="$SHARED/release-702"
BAYESNEC_REPO="${BAYESNEC_REPO:-../bayesnec}"
COMMIT=$(sed -n 's/^commit: //p' hpc/bayesnec.lock)
git -C "$BAYESNEC_REPO" cat-file -e "$COMMIT^{commit}"

src=$(mktemp -d); trap 'rm -rf "$src"' EXIT
git -C "$BAYESNEC_REPO" archive "$COMMIT" | tar -x -C "$src"
echo "$COMMIT" > "$src/COMMIT"

ssh "$HOST" "mkdir -p '$ROOT/logs'"
rsync -a --delete --exclude 'local.conf' R analysis hpc shim README.md CLAUDE.md \
  "$HOST:$ROOT/"
rsync -a --delete release-702/ "$HOST:$ROOT/jobs/"
rsync -a manifest.csv "$HOST:$ROOT/jobs/manifest-expected.csv"
rsync -a --delete "$src/" "$HOST:$ROOT/bayesnec-src-702/"
ssh "$HOST" "[ -e '$ROOT/bayesnec-precompile.sif' ] ||
  ln '$SHARED/bayesnec-precompile.sif' '$ROOT/bayesnec-precompile.sif'"
{ echo "deployed: $(date -Is)"
  echo "from: $(hostname):$(pwd)"
  echo "compendium commit: $(git rev-parse HEAD)"
  cat hpc/bayesnec.lock; } | ssh "$HOST" "cat > '$ROOT/PROVENANCE'"
echo "deployed $COMMIT to $HOST:$ROOT"
echo "submit: ssh $HOST 'cd $ROOT && bash jobs/submit702.sh'"
