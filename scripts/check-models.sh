#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/checks
swiftc -parse-as-library -swift-version 5 -module-cache-path .build/checks/module-cache Sources/Odock/LayoutSafety.swift Sources/Odock/Models.swift Sources/Odock/MacDock.swift Sources/Odock/AutomaticDocks.swift Sources/Odock/WebsiteIcon.swift Sources/Odock/SystemControlKind.swift Sources/Odock/DockGrid.swift Sources/Odock/DockEdgeArrangement.swift Sources/Odock/DockEditing.swift Sources/Odock/Profiles.swift Sources/Odock/ProductivityStore.swift Sources/Odock/UpdateChecker.swift Sources/Odock/FocusTimer.swift Sources/Odock/SearchBackup.swift Sources/Odock/Theme.swift Sources/Odock/DockAppearance.swift scripts/ModelChecks.swift -o .build/checks/model-checks
.build/checks/model-checks
