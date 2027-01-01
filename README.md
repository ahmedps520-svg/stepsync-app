# Step Sync for iPhone

A rhythm game for your feet. Hold the iPhone above them, step to real music, and the camera turns every lift, stomp and slide into a hit. Written in Swift, without any packages from others. Needs iOS 17.

**Start with [handoff.md](handoff.md)**: what the user decided, how things work, and what has and has not been tested. [APP_STORE.md](APP_STORE.md) leads to the App Store.

## In the game

- **The street:** a pixel street in 3D, red tiles for the left foot, cyan ones for the right, and a giant over the houses who shows the next step and catches fire when the song peaks. Eight places, eight giants.
- **Tour:** those eight places with six stages each. Later stages run faster or want exact timing, and each place ends with a finale where mistakes cost more energy.
- **Songs:** 48 by real musicians, all on the phone, so nothing has to load. One to four flames say how demanding the steps are.
- **My music:** any audio file, or the sound of a video from Photos. The phone finds the beat, makes the steps and rates them.
- **Tiles:** steps, long holds while the other foot goes on, two with the same foot, both feet at once, and stretches where you freeze or shuffle.
- **Energy:** mistakes empty the bar with the heart, faster on harder levels, and good steps fill it. When it runs low, the street turns red and the giant gets furious. At zero the song is lost. Within five seconds it can go on right there, for a small purchase or once a day for free with Pro.
- **Feet or fingers:** the street runs into the live camera picture, so you see your own feet on it, or you tap the two halves of the screen.
- **Around it:** levels, daily missions, a daily song, a streak and 13 pairs of shoes.

## Where things are

| Folder             | What                                                                                           |
| ------------------ | ---------------------------------------------------------------------------------------------- |
| `StepSync/Core`    | Finding the beat, making the tiles, scoring, noticing steps. Runs on Linux too                 |
| `StepSync/Engine`  | Music and sounds, camera, vibration                                                            |
| `StepSync/Render`  | The street: `Show` says what happens, `Street` builds it, `Painter` and `Shaders.metal` draw it |
| `StepSync/App`     | `Director` runs the app, `Game` one round, `Profile` what is remembered, `Store` the purchases |
| `StepSync/Screens` | Everything with words, in SwiftUI                                                              |
| `StepSync/Art`     | The pixel art, made by `tools/art` of the website                                              |
| `StepSync/Music`   | The songs, their beats and `songs.json` with credits and licences                              |
| `Tools`            | Checks and the scripts behind the songs                                                        |

## Build and test

Open `StepSync.xcodeproj` in Xcode and run it. The simulator has no camera, so the app shows itself drawn feet there.

Without a Mac, the core can be tested with `swift test`, and every push builds the app on GitHub, plays two songs in a simulator and taps through all screens. The logs hold pictures as lines `PICTURE name data END`.

`Tests/Files` has a video and a song for these tests, cut from music that is free to use (CC0).

`swift run stepcli` prints beats, tiles or noticed steps for raw files, see the top of `Tools/stepcli/main.swift`.
