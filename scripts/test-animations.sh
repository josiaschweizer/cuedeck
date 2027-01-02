#!/bin/zsh
# Checks the animation and transition logic of the Mac app with docs/animation-cases.json and
# docs/transition-cases.json. The web version runs the same cases in `pnpm test`.
set -euo pipefail
cd "${0:A:h}/.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
BUILD=$(mktemp -d)
trap 'rm -r "$BUILD"' EXIT
MODEL=(Block BlockFrame PropertyValues OpenFields JSONValue SlideAnimation Slide SlideTimeline SlideChange)
PROPERTIES=(PropertyDescription PropertyBlending)
for NAME in animation transition; do
  xcrun swiftc -swift-version 5 -enable-bare-slash-regex -parse-as-library -o "$BUILD/$NAME" \
    cuedeck/Document/${^MODEL}.swift cuedeck/Blocks/Interface/${^PROPERTIES}.swift scripts/$NAME-tests.swift
  "$BUILD/$NAME" docs/$NAME-cases.json
done
