#!/bin/bash
# Runs the tests that tap through the app, and prints their pictures into the
# log. taps.sh device
device=$1
xcrun simctl bootstatus "$device" | tail -1
# A video for Photos and a song for Files, as a player would have them.
xcrun simctl addmedia "$device" Tests/Files/clip.mp4
xcrun simctl launch "$device" com.apple.DocumentsApp > /dev/null; sleep 8
xcrun simctl terminate "$device" com.apple.DocumentsApp
store=$(xcrun simctl get_app_container "$device" com.apple.DocumentsApp groups | grep FileProvider.LocalStorage | cut -f2)
echo "Files are in $store"
mkdir -p "$store/File Provider Storage" && cp Tests/Files/Kitchen.mp3 "$store/File Provider Storage/"
xcodebuild -project StepSync.xcodeproj -scheme StepSync -configuration Debug -destination "id=$device" \
  -derivedDataPath build -resultBundlePath taps.xcresult test > taps.log 2>&1
result=$?
grep -E "error:|LOST TAP|Test Case .*(passed|failed)|\*\* TEST" taps.log | sort -u | cut -c1-400
[ $result = 0 ] || grep -A60 "^ *.*Application, 0x" taps.log | cut -c1-200 | head -260
xcrun xcresulttool export attachments --path taps.xcresult --output-path taps > /dev/null
python3 - <<'P'
import base64, json, pathlib, re, subprocess
for test in json.load(open("taps/manifest.json")):
    for a in test["attachments"]:
        name = re.match(r"tap-[A-Za-z0-9 -]+?(?=_\d|\.)", a["suggestedHumanReadableName"])
        if not name: continue
        name = name[0].replace(" ", "-")
        subprocess.run(["sips", "-Z", "1000", "-s", "format", "jpeg", "-s", "formatOptions", "65", "taps/" + a["exportedFileName"], "--out", "taps/" + name + ".jpg"], capture_output=True)
        print("PICTURE", name + ".jpg", base64.b64encode(pathlib.Path("taps/" + name + ".jpg").read_bytes()).decode(), "END")
P
exit $result
