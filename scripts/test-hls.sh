#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
android_dir="${FANSTAGE_ANDROID_DIR:-$repo_dir/../FanStage}"
cd "$repo_dir"
if lsof -iTCP:28766 -sTCP:LISTEN -t >/dev/null; then echo 'Test port unavailable'; exit 1; fi
sim_id="$(xcrun simctl list devices booted -j | python3 -c 'import json,sys; print(next(x["udid"] for ds in json.load(sys.stdin)["devices"].values() for x in ds if x["state"] == "Booted" and x["name"].startswith("iPhone")))')"
python3 -m http.server 28766 --bind 127.0.0.1 --directory "$android_dir/android/app/src/androidTest/assets/player001" > /tmp/fanstage-hls-server.log 2>&1 &
server_pid=$!
cleanup() { xcrun simctl spawn "$sim_id" launchctl unsetenv FANSTAGE_TEST_HLS || true; kill "$server_pid" 2>/dev/null || true; }
trap cleanup EXIT
xcrun simctl spawn "$sim_id" launchctl setenv FANSTAGE_TEST_HLS http://127.0.0.1:28766/master.m3u8
xcodebuild -project FanStage.xcodeproj -scheme FanStage -destination "platform=iOS Simulator,id=$sim_id" -derivedDataPath "${FANSTAGE_DERIVED_DATA:-/tmp/FanStageiOSDerived}" CODE_SIGNING_ALLOWED=NO test > /tmp/fanstage-hls-test.log 2>&1
rg 'testHLSWhenConfigured|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)' /tmp/fanstage-hls-test.log | tail -10
