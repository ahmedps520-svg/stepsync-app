# Step Sync app handoff

On January 1, 2027 the user tried the first app on TestFlight, the website in a wrapper, and asked for a rebuild from scratch: “utterly unacceptable”, “it’s still like a website”, “the songs don’t even load”, “the songs are honestly terrible”, “there’s no custom songs”, “there’s not a lot going on”. This repository now holds a native program that shares no code with that one. The [website](https://projects.mamar.site/stepsync/) was rewritten as well and lives in [mamar/dev/stepsync](https://github.com/ahmedps520-svg/mamar/tree/claude/stoic-noether-sotqk5/dev/stepsync). Only the pixel art and the difficulty of the songs come from there.

## What the user decided

| Topic    | Decision                                                                                                                                                                                                                     |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Look     | Like the “tap to the beat” videos on TikTok: a pixel street at night in 3D, chunky red and cyan tiles, a giant that powers up. They sent one as the example. Earlier looks: neon glass “ai slop”, a loud poster “too arty and crazy”, calm print “the look is just terrible” |
| Songs    | Keep them. Each has a difficulty from 1 to 4                                                                                                                                                                                  |
| Tiles    | Not “just repetitive left, right”. Long holds while the other foot goes on, the same foot twice, both feet at once, also for the player’s own music. From a video they showed: “Don’t actually copy the design”                 |
| Input    | No pose model and no rings on the toes. That version noticed nothing on their real iPhone. Movement on the left or right side counts, which they called “not perfect, but it’s acceptable”                                     |
| Videos   | “dont collect and keep videos”. Nothing is recorded or sent                                                                                                                                                                   |
| Losing   | “the game doesn't punish mistakes enough”. An energy bar apart from Fever, less tolerance on harder levels, a screen that gets “redder and redder” and an angrier giant, “until when it hits to zero it closes and says failed”. Then a pop-up with five seconds and “not now”: $2.99 to go on “right where you stopped at”, and one free continue a day with Pro |
| Business | App Store, a free and a paid tier, many songs                                                                                                                                                                                 |

## Rules that must not be broken

- **No picture from the camera is recorded, sent or kept.** The legal pages and the App Store answers promise that.
- Every song needs a documented licence and an entry in `StepSync/Music/songs.json`, which feeds the credits. Creative Commons Attribution forbids locking a song technically, so the files lie openly in the app.
- The keys for Apple are secrets of this repository. They never belong into a file, a log or a chat.

## The look

A low-resolution street that is enlarged without smoothing, so every dot is square. Left is always red, right always cyan, gold is for what matters most. Two pixel fonts: Press Start 2P for titles, buttons and numbers, Jersey 10 for everything else. Buttons are plates that go down under the finger. The design is our own: no characters, names or pictures from the video the user sent.

- `Art/` has one sheet of pictures for each place, the shoes and the covers, and `worlds.json` with the colors of the places. They are made by `tools/art` in the website's folder. The alpha of a sheet says what shines: 255 is paint, 192 is light. So they are loaded without multiplying the colors.
- `Render/Show.swift` decides what happens and where, in points. `Render/Street.swift` turns that into a list of flat pieces in 3D. Both know nothing about Metal, so they also run on Linux.
- `Render/Painter.swift` and `Shaders.metal` draw the pieces into a small picture, then the glow, and enlarge both.
- The giant shows the step that comes next. It jumps for both feet, and burns during Fever and at the peak of a song.
- With the camera, the road fades into the live picture at the frames, so the player sees their own feet there. The side that moves glows.

## The flames

`Core/Rating.swift` measures the steps of a song: how many there are, how dense the busiest eight seconds get, and how often one foot stays down, both jump or one goes twice. The bundled songs carry their number in `songs.json`. It is the same as on the website, except for four songs whose steps differ too much here. A test keeps every number within one flame of what the steps say. Own songs are rated when they are added.

## How a step becomes a hit

1. `FeetCamera` takes up to 60 pictures a second and shrinks each to 160 grey pixels across.
2. `Core/Motion.swift` cancels the shaking of the hand and measures what still moves on each side of the line. `Core/Sync.swift`, a small learned model, helps with quiet toe taps.
3. `Core/Round.swift` matches steps to tiles. Setting off on the beat counts as well as landing on it, and extra movement costs nothing.
4. `Timing` learns while playing how much later the camera sees a step than the player hears the music.

Tiles come from `Core/Analysis.swift`, which finds beats, bars and the parts of a song, and `Core/Choreographer.swift`, which writes phrases for them. The same song always gets the same steps.

## Energy and losing

`Round` starts with a full bar. What a miss costs and a perfect step gives back is in `Round.Rules`:

| Level  | A miss | Misses in a row | A perfect step |
| ------ | -----: | --------------: | -------------: |
| Easy   |    7 % |              15 |          3.5 % |
| Normal |   10 % |              10 |          2.5 % |
| Hard   |   13 % |               8 |          1.8 % |
| Expert |   17 % |               6 |          1.4 % |

- With the camera, mistakes cost 30 % less, because it overlooks some steps. Nobody should pay for that.
- A finale costs 25 % more, the very first song half. Letting go of a hold counts as a miss with fingers and as half of one with the camera. Extra taps cost a third, moving in a Freeze a whole one, a failed Shuffle half.
- Below half, `Show` turns the street red from the edges inward and brings the giant closer. Near 40 % it switches to the third row of its pictures, with red fire. Below 30 % there is a heartbeat on every beat.
- At zero `Game` slows the song down, the picture closes around the face, and `Store.offer()` decides what comes next: a continue that is already paid for, the free one of the day with Pro, or a new one for the price Apple reports. Without any of them the results come right away.
- If Apple does not answer for 8 seconds, “Not now” works again, so that nobody is stuck. A payment that arrives later is kept as a continue.
- The five seconds stand still while Apple asks for the payment. A paid continue is written down before the transaction is finished, and kept for the next lost song if something comes in between.
- While Pro is not for sale, everyone has one free continue a day.

## TestFlight

Version 2.0, build 5, was uploaded on January 2, 2027 from `2d78920` on `claude/native-rebuild`. It is the one for the App Store. Build 4 is the first with energy, Failed and the continue, but its offer could get stuck when Apple does not answer. The continue and the three Pro purchases were created in App Store Connect on January 2, 2027. Once the app gets their prices, the free limits apply. `main` holds the native app since January 2, 2027. The old website in a wrapper ends with `157c4f7` in its history. From April 2027 on, Apple only takes apps built with the iOS 27 SDK.

The game rules are checked on Linux. The other three checks need a Mac, and GitHub cancels them when none is free within 15 minutes. Repeat them in that case, it is not an error in the app.

## Tested

| Where                     | What                                                                                                                                                                          |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Any computer              | 27 tests of the core. Two play whole songs with drawn feet through the real detector and the score, one of them with slow and uneven feet. At most two steps may be missed, and every Freeze and Shuffle has to work. Still feet may not count as a step |
| Simulator, by itself      | Two whole songs at 60 pictures a second, one with the camera and drawn feet, and a third one that is lost                                                                                                   |
| Simulator, tapped through | The first start, double tap and pinch, the tour, pause, the camera check, a song from Files, a video from Photos, search, shoes, settings, the next stage after a whole song, and losing, going on and losing again |

Not tested: **anything on a real iPhone**. That means the real camera, the delay of the real speaker, vibration, purchases, and adding a song or a video.

## Checklist for a real iPhone

1. Home: music plays and the giant dances to its beat. The arrows turn to other songs and places. Double tap anywhere: nothing zooms.
2. Play with the feet. Lift each foot once: its side lights up and a ring appears at the toes.
3. Play a stage. Are hits called late or early all the time? After a song, Settings shows the measured delay.
4. My music: add a file and a video.
5. Does it stay smooth after ten minutes, and does the phone get hot?

If steps are missed, ask for the floor, the shoes, the light and how far the phone was from the feet. A screen recording helps most.

## Pictures without a Mac

Every push plays two songs in a simulator and taps through the app like a player would (`Tests/TapTests`). The logs of **Play in the simulator** and **Tap through the app** have the pictures. The workflow **Pictures of the scene** draws only the street and is done in a minute.
