#!/bin/zsh
# Build FPV Latency, install it on the connected iPhone and launch it. A separate app: OverLap's data is untouched.
# Env: DEVICE=<name|udid> (default: the first connected iPhone)
set -euo pipefail
BUNDLE_ID="fr.nchez.fpvtimer.latency"
cd "$(dirname "$0")/.."

if [[ -z "${DEVICE:-}" ]]; then
  json="$(mktemp)"; trap 'rm -f "$json"' EXIT
  xcrun devicectl list devices --json-output "$json" >/dev/null
  DEVICE="$(/usr/bin/python3 - "$json" <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hw = d.get("hardwareProperties", {})
    if hw.get("deviceType") == "iPhone" and hw.get("reality") == "physical" and d.get("connectionProperties", {}).get("tunnelState") != "unavailable":
        print(d["identifier"]); break
PY
)"
  [[ -n "$DEVICE" ]] || { echo "No connected iPhone found (unlock it, or set DEVICE=…)" >&2; exit 1; }
fi

xcodegen generate --spec project.yml --quiet
xcodebuild build -scheme FPVLatency -configuration Debug -destination "id=$DEVICE" \
  -derivedDataPath build -allowProvisioningUpdates -quiet
xcrun devicectl device install app --device "$DEVICE" build/Build/Products/Debug-iphoneos/FPVLatency.app
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE_ID"
echo "✓ done"
