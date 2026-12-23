#!/bin/bash
# Shared settings of the 702 re-run. Sourced by each job in this directory.
#
# The run has a study root of its own, so that it writes nothing outside it:
# manifest.rds and manifest.csv, which every script reads from the working
# directory, would otherwise replace those of the shared study root.
ROOT=/export/scratch/rfisher/grouping-structures/release-702
export GRP_STUDY="$ROOT"
export GRP_LIB="$ROOT/lib-702" GRP_SRC="$ROOT/bayesnec-src-702"
export GRP_UNITS=units-702 GRP_STORE=store-702
source "$ROOT/hpc/job-common.sh"
