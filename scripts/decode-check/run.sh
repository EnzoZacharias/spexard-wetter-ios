#!/usr/bin/env bash
# Builds the check from the app's own data files and runs it on a folder with answers.
set -euo pipefail
cd "$(dirname "$0")/../.."
FOLDER=${1:-SpexardWetter/Resources}
OUT=$(mktemp -d)
# Loader.swift is left out (UIKit)
FILES=(SpexardWetter/Data/{API,Format,Glossary,LiveStrip,Symbols,WeatherDerived,DayParts}.swift SpexardWetter/Data/Models*.swift)
swiftc -swift-version 5 -suppress-warnings -o "$OUT/decode-check" "${FILES[@]}" scripts/decode-check/{main,rules,pages}.swift
"$OUT/decode-check" "$FOLDER"
