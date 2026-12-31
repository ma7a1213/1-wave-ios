#!/bin/bash
# CI only. Inspect the simulator's persisted AVPlayer times while a different app is in front.
set -euo pipefail
test "$GITHUB_ACTIONS" = true
cd "$(dirname "$0")"
bundle=org.onewave.community.ios
record=loc-jukebox-5261-the-stars-and-stripes-forever
xcrun simctl bootstatus "$PHONE" -b
xcrun simctl install "$PHONE" Derived/Build/Products/Debug-iphonesimulator/OneWave.app
SIMCTL_CHILD_TEST_ARCHIVE_RECORD="$record" xcrun simctl launch --terminate-running-process "$PHONE" "$bundle"
root=$(xcrun simctl get_app_container "$PHONE" "$bundle" data)
file="$root/Library/Application Support/Library.json"
mkdir -p ../screenshots
position() {
  python3 - "$file" "$record" <<'PY'
import json,sys,pathlib
path=pathlib.Path(sys.argv[1])
data=json.loads(path.read_bytes()) if path.exists() else {}
queue=data.get("queue",[])
assert len(queue)<10000
current=queue[data["index"]] if queue else ""
print(int(data.get("position",0)) if sys.argv[2] in current else -1)
PY
}
for ((i=0;i<60;i++)); do
  if (( $(position) >= 5 )); then break; fi
  sleep 2
done
xcrun simctl io "$PHONE" screenshot ../screenshots/Playing.png
test "$(position)" -ge 5
xcrun simctl launch "$PHONE" com.apple.Preferences
sleep 5
before=$(position)
xcrun simctl io "$PHONE" screenshot ../screenshots/OtherApp.png
sleep 33
after=$(position)
echo "BACKGROUND_SAVED|$before|$after"
test "$before" -ge 5
test "$((after-before))" -ge 12
xcrun simctl launch "$PHONE" "$bundle"
sleep 3
xcrun simctl io "$PHONE" screenshot ../screenshots/Returned.png
xcrun simctl terminate "$PHONE" "$bundle"
