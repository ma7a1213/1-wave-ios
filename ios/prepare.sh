#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
gzip -dc ../shared/res/raw/stations.bin > App/Stations.tsv
xcodegen generate
