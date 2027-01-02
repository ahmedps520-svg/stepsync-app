#!/bin/bash
# Takes the screenshots for the App Store in full size and prints them into the
# log in parts. The one with the camera has to come from a real iPhone.
# store.sh device StepSync.app
device=$1 app=$2 id=site.mamar.stepsync
mkdir -p shots
xcrun simctl bootstatus "$device" | tail -1
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install "$device" "$app"

picture() {
  xcrun simctl io "$device" screenshot "shots/$1.png" > /dev/null 2>&1
  sips -s format jpeg -s formatOptions 88 "shots/$1.png" --out "shots/$1.jpg" > /dev/null
  base64 -i "shots/$1.jpg" | tr -d '\n' | fold -w 60000 | awk -v n="$1" '{ print "PART " n " " NR " " $0 " END" }'
  echo "SIZE $1 $(sips -g pixelWidth -g pixelHeight "shots/$1.png" | awk '/pixel/ { printf "%s ", $2 }')"
}
open_screen() {  # name, seconds to wait, more arguments
  local name=$1 wait=$2; shift 2
  (xcrun simctl launch --console-pty --terminate-running-process "$device" $id -robot -open "$name" "$@" > "shots/$name.log" 2>&1) &
  for _ in $(seq 100); do grep -q "ROBOT open" "shots/$name.log" 2>/dev/null && break; sleep 2; done
  sleep "$wait"
}
for name in home tour songs mine locker; do open_screen $name 8; picture $name; done
# Three songs in different places, with a few pictures of each to choose from.
for song in $SONGS; do
  open_screen play 24 -song "$song"
  for i in 1 2 3 4; do picture "$song-$i"; sleep 2; done
done
# The furious giant.
open_screen lose 19
for i in 1 2 3 4; do picture "lose-$i"; done
