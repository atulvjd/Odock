#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/checks
sources=()
for file in Sources/Odock/*.swift; do
    if [[ "$file" != "Sources/Odock/App.swift" ]]; then sources+=("$file"); fi
done
swiftc -parse-as-library -swift-version 5 -module-cache-path .build/checks/module-cache "${sources[@]}" scripts/ToolChecks.swift -o .build/checks/tool-checks
.build/checks/tool-checks
