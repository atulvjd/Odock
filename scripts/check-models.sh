#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/checks
swiftc -parse-as-library -swift-version 5 -module-cache-path .build/checks/module-cache Sources/Odock/Models.swift Sources/Odock/WebsiteIcon.swift scripts/ModelChecks.swift -o .build/checks/model-checks
.build/checks/model-checks
