#!/bin/bash
# Opens the screens of the app in a simulator, plays one song by itself and one
# with drawn feet in front of the camera, loses a third one, and prints small pictures of
# everything into the log.
# simulator.sh device StepSync.app
device=$1 app=$2 id=site.mamar.stepsync
mkdir -p shots
xcrun simctl bootstatus "$device" | tail -1
xcrun simctl install "$device" "$app"
xcrun simctl privacy "$device" grant camera $id || true

picture() {
  xcrun simctl io "$device" screenshot "shots/$1.png" > /dev/null 2>&1
  sips -Z 1000 -s format jpeg -s formatOptions 65 "shots/$1.png" --out "shots/$1.jpg" > /dev/null
  echo "PICTURE $1.jpg $(base64 -i "shots/$1.jpg" | tr -d '\n') END"
}
open_screen() {  # name, seconds to wait, more arguments
  local name=$1 wait=$2; shift 2
  (xcrun simctl launch --console-pty --terminate-running-process "$device" $id -robot -open "$name" "$@" > "shots/$name.log" 2>&1) &
  for _ in $(seq 100); do grep -q "ROBOT open" "shots/$name.log" 2>/dev/null && break; sleep 2; done
  sleep "$wait"
}
for name in home welcome tour songs card stage mine locker settings pro missions credits check; do
  open_screen $name 7
  picture $name
  grep "ROBOT" "shots/$name.log" | tail -1
done
# In the check one foot steps once, and that has to count.
open_screen check 16; picture check-step
open_screen first 2; picture count
# Two whole songs, with a picture now and then.
song() {  # name, pictures
  open_screen "$1" 12
  for i in $(seq 45); do
    [ "$i" -le "$2" ] && picture "$1-$i"
    grep -q "ROBOT result" "shots/$1.log" && break
    sleep 6
  done
  sleep 3; picture "$1-results"
  echo "--- the log of $1"
  grep "ROBOT" "shots/$1.log" | cut -c1-240 | tail -40
}
song play 7
song feet 8
# A song that is lost after a good start: red screen, Failed and the offer.
open_screen lose 15
for i in $(seq 18); do
  picture "lose-$i"
  grep -q "ROBOT result" shots/lose.log && break
done
grep "ROBOT" shots/lose.log | cut -c1-240 | tail -12
grep -hiE "fatal|crash|error" shots/*.log | cut -c1-240 | sort | uniq -c | head -20
grep -q "ROBOT result" shots/play.log && grep -q "ROBOT result" shots/feet.log && grep -q " lost time" shots/lose.log && grep -q "ROBOT result" shots/lose.log
