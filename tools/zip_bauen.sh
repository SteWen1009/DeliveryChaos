#!/bin/sh
# Baut aus dem letzten Commit das ZIP zum Weitergeben: build/DeliveryChaos.zip
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
touch build/.gdignore
git archive --format=zip --prefix=DeliveryChaos/ -o build/DeliveryChaos.zip HEAD
ls -lh build/DeliveryChaos.zip
