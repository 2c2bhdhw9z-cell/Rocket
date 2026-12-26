#!/bin/bash
# Pictures of the app on a simulator, straight from the demo data: look.sh <Rocket.app> <folder> [screen names, or "all"]
# The names are the ones in RocketUITests/ScreenshotTests.swift ("06-workspace-chat"). "launch" adds the launch, moment by moment.
set -euo pipefail
app=$1 out=$2 want=${3:-all}
mkdir -p "$out"
phone=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
all = [d for r, ds in json.load(sys.stdin)["devices"].items() if "iOS-26" in r for d in ds]
print(next((d["udid"] for n in ("iPhone 17 Pro", "iPhone 17", "iPhone 16 Pro") for d in all if d["name"] == n), all[0]["udid"]))')
xcrun simctl boot "$phone" || true
xcrun simctl bootstatus "$phone" -b >/dev/null
xcrun simctl status_bar "$phone" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$phone" "$app"
shoot() { # name, seconds to wait, arguments
  local name=$1 wait=$2; shift 2
  xcrun simctl launch --terminate-running-process "$phone" com.rocket.app "$@" >/dev/null || { echo "$name did not open"; return; }
  sleep "$wait"
  xcrun simctl io "$phone" screenshot --type=png "$out/$name.png" >/dev/null 2>&1 || echo "$name: no picture"
  xcrun simctl spawn "$phone" launchctl list | grep com.rocket.app >/dev/null || echo "$name: Rocket closed by itself"
}
# The first opening is slow; don't let it spoil a picture.
shoot warm-up 12 -demo && rm -f "$out/warm-up.png"
python3 - "$want" <<'P' > /tmp/screens.txt
import re, sys
want = sys.argv[1].split()
for name, args in re.findall(r'\("(\d\d-[^"]+)", \[([^\]]*)\]\)', open('RocketUITests/ScreenshotTests.swift').read()):
    if 'all' in want or name in want or name.split('-')[0] in want:
        for mode in ('dark', 'light'): print(f'{name}-{mode}', '-demo', '-appearance', mode, *re.findall(r'"([^"]*)"', args))
P
while read -r name args <&3; do
  # shellcheck disable=SC2086
  shoot "$name" 3 $args
done 3< /tmp/screens.txt
if [[ " $want " == *" launch "* ]]; then
  for t in 0 0.6 1.2 2.0 2.7 3.4 4.2 4.6 5.4; do shoot "launch-$t" 14 -demo -launch -launch-at "$t"; done
  xcrun simctl terminate "$phone" com.rocket.app || true
  xcrun simctl io "$phone" recordVideo --codec h264 --force /tmp/launch.mov & rec=$!
  sleep 3
  xcrun simctl launch "$phone" com.rocket.app -demo -launch -appearance dark -screen workspace-continued >/dev/null
  sleep 18
  kill -INT $rec; wait $rec || true
  avconvert --source /tmp/launch.mov --preset Preset960x540 --output "$out/launch.mp4" --replace >/dev/null || cp /tmp/launch.mov "$out/launch.mp4"
  plutil -p "$app/Info.plist" | grep -i launch || true
  ls "$app" | grep -i -E "storyboard|car$|metallib" || true
  xcrun simctl spawn "$phone" log show --last 3m --style compact --predicate 'process == "splashboardd" OR (process == "SpringBoard" AND eventMessage CONTAINS[c] "launch" AND eventMessage CONTAINS "com.rocket.app" AND messageType >= 16)' 2>/dev/null | tail -40 | cut -c1-400 || true
fi
cd "$out" && for f in *.png; do sips -s format jpeg -s formatOptions 82 --resampleWidth 603 "$f" --out "${f%.png}.jpg" >/dev/null && rm "$f"; done
ls | wc -l
