#!/bin/bash
# Adds a song from Files again and again on a fresh simulator, once in each of
# the two ways to open the picker, and shows the picker's own log.
device=$1
xcodebuild -project StepSync.xcodeproj -scheme StepSync -configuration Debug -destination "id=$device" \
  -derivedDataPath build build-for-testing > build.log 2>&1 || { grep error: build.log | sort -u | head; exit 1; }
for turn in 1 2 3 4; do for way in old new; do
  xcrun simctl shutdown "$device" 2>/dev/null; xcrun simctl erase "$device"; xcrun simctl boot "$device"
  xcrun simctl bootstatus "$device" > /dev/null
  xcrun simctl launch "$device" com.apple.DocumentsApp > /dev/null; sleep 8
  xcrun simctl terminate "$device" com.apple.DocumentsApp
  store=$(xcrun simctl get_app_container "$device" com.apple.DocumentsApp groups | grep FileProvider.LocalStorage | cut -f2)
  mkdir -p "$store/File Provider Storage" && cp Tests/Files/Kitchen.mp3 "$store/File Provider Storage/"
  TEST_RUNNER_PICKER=$way xcodebuild -project StepSync.xcodeproj -scheme StepSync -configuration Debug -destination "id=$device" \
    -derivedDataPath build -only-testing:TapTests/TapTests/test4ASongOfMyOwn test-without-building > taps.log 2>&1 && r=passed || r=failed
  echo "WAY $way $turn $r, lost taps: $(grep -c "LOST TAP" taps.log) $(grep -o "error: .*" taps.log | sort -u | head -2 | tr '\n' ' ')"
  xcrun simctl spawn "$device" log show --last 4m --style compact --predicate '(process == "StepSync" OR process CONTAINS "ocument" OR process CONTAINS "iles" OR process CONTAINS "fileprovider" OR process CONTAINS "FileProvider" OR process CONTAINS "LocalStorage") AND (messageType == error OR messageType == fault OR eventMessage CONTAINS[c] "pick" OR eventMessage CONTAINS "Kitchen")' 2>/dev/null \
    | grep -iE "pick|kitchen|sandbox|bookmark|error" | grep -viE "CoreAudio|AVAudio|Metal" | cut -c1-330 | awk '!seen[substr($0,60)]++' | tail -45 | sed "s/^/LOG $way $turn /"
done; done
