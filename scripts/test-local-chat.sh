#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
android_dir="${FANSTAGE_ANDROID_DIR:-$repo_dir/../FanStage}"
cd "$repo_dir"
export FANSTAGE_DB_USER=ios_integration
export FANSTAGE_DB_PASSWORD="$(openssl rand -hex 24)"
export FANSTAGE_TOKEN_ALICE="$(openssl rand -hex 32)"
export FANSTAGE_TOKEN_BOB="$(openssl rand -hex 32)"
export FANSTAGE_PORT=28765
project=fanstage-ios-validation-$(openssl rand -hex 4)
sim_id="$(xcrun simctl list devices booted -j | python3 -c 'import json,sys; print(next(x["udid"] for ds in json.load(sys.stdin)["devices"].values() for x in ds if x["state"] == "Booted" and x["name"].startswith("iPhone")))')"
proxy_pid=""
cleanup() {
 if [ -n "$proxy_pid" ]; then kill "$proxy_pid" 2>/dev/null || true; fi
 xcrun simctl spawn "$sim_id" launchctl unsetenv FANSTAGE_TEST_ACK_PROXY || true
 xcrun simctl spawn "$sim_id" launchctl unsetenv FANSTAGE_TEST_URL || true
 xcrun simctl spawn "$sim_id" launchctl unsetenv FANSTAGE_TEST_TOKEN || true
 docker compose -p "$project" -f $android_dir/compose.yaml down >/dev/null 2>&1 || true
}
trap cleanup EXIT
if lsof -iTCP:28765 -iTCP:28767 -sTCP:LISTEN -t >/dev/null; then echo 'Test port unavailable'; exit 1; fi
docker compose -p "$project" -f $android_dir/compose.yaml up --build -d >/tmp/fanstage-ios-compose.log 2>&1
for i in {1..60}; do if curl -fsS http://127.0.0.1:28765/health >/dev/null 2>&1; then break; fi; sleep 1; done
curl -fsS http://127.0.0.1:28765/health >/dev/null
python3 "$repo_dir/scripts/drop-chat-ack.py" >/tmp/fanstage-ios-proxy.log 2>&1 &
proxy_pid=$!
xcrun simctl spawn "$sim_id" launchctl setenv FANSTAGE_TEST_ACK_PROXY http://127.0.0.1:28767
xcrun simctl spawn "$sim_id" launchctl setenv FANSTAGE_TEST_URL http://127.0.0.1:28765
xcrun simctl spawn "$sim_id" launchctl setenv FANSTAGE_TEST_TOKEN "$FANSTAGE_TOKEN_ALICE"
test_selection="${FANSTAGE_TEST_SELECTION:--only-testing:FanStageTests}"
xcodebuild -project FanStage.xcodeproj -scheme FanStage -destination "platform=iOS Simulator,id=$sim_id" -derivedDataPath "${FANSTAGE_DERIVED_DATA:-/tmp/FanStageiOSDerived}" CODE_SIGNING_ALLOWED=NO $test_selection test > /tmp/fanstage-integration-test.log 2>&1
rg 'testLostAcknowledgement|testLocalServerIntegration|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)' /tmp/fanstage-integration-test.log | tail -12
