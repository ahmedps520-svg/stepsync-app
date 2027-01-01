# Step Sync app handoff

On January 1, 2027 the user tried the first app on TestFlight, the website in a wrapper, and asked for a rebuild from scratch: “utterly unacceptable”, “it’s still like a website”, “the songs don’t even load”, “the songs are honestly terrible”, “there’s no custom songs”, “there’s not a lot going on”. This repository now holds a native program that shares no code with that one. The [website](https://projects.mamar.site/stepsync/) was rewritten as well and lives in [mamar/dev/stepsync](https://github.com/ahmedps520-svg/mamar/tree/claude/stoic-noether-sotqk5/dev/stepsync). Nothing is copied from there to here.

## What the user decided

| Topic    | Decision                                                                                                                                                                                                                     |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Look     | Neon and glass: “it looks and feels like ai slop, but the core concept is good”. A loud poster: “too arty and crazy”, “still keep it like a art project”. They said yes to the calm print look                                   |
| Tiles    | Not “just repetitive left, right”. Long holds while the other foot goes on, the same foot twice, both feet at once, also for the player’s own music. From a video they showed: “Don’t actually copy the design”                 |
| Input    | No pose model and no rings on the toes. That version noticed nothing on their real iPhone. Movement on the left or right side counts, which they called “not perfect, but it’s acceptable”                                     |
| Videos   | “dont collect and keep videos”. Nothing is recorded or sent                                                                                                                                                                   |
| Business | App Store, a free and a paid tier, many songs                                                                                                                                                                                 |

## Rules that must not be broken

- **No picture from the camera is recorded, sent or kept.** The legal pages and the App Store answers promise that.
- Every song needs a documented licence and an entry in `StepSync/Music/songs.json`, which feeds the credits. Creative Commons Attribution forbids locking a song technically, so the files lie openly in the app.
- The keys for Apple are secrets of this repository. They never belong into a file, a log or a chat.

## The look

Quiet paper, two inks, dots like in a newspaper. The left foot is always the warm ink and the right foot the cool one. Soles are the theme: they walk down the home screen, they are the covers, the stages of the tour, the shoes, the results and the icon. One font, Familjen Grotesk. No glow, no gradients, no glass, no symbols where a word does.

- `Render/Worlds.swift` has the eight floors with their colors, `Render/Shoes.swift` the 13 pairs. Their pictures are in `Prints/`: a sole is a stencil, a shoe holds darkness in red and color in green.
- `Render/Show.swift` decides what is drawn, in points and without Metal. `Shaders.metal` prints it. Inks multiply, so they darken each other where they overlap. Shoes are first cut out with blank paper.
- The camera picture is turned into dots by comparing each spot with its surroundings (`Core/Gray.swift`), so a shadow across the floor stays paper. The side that moves turns into its own color.

## How a step becomes a hit

1. `FeetCamera` takes up to 60 pictures a second and shrinks each to 160 grey pixels across.
2. `Core/Motion.swift` cancels the shaking of the hand and measures what still moves on each side of the line. `Core/Sync.swift`, a small learned model, helps with quiet toe taps.
3. `Core/Round.swift` matches steps to tiles. Setting off on the beat counts as well as landing on it, and extra movement costs nothing.
4. `Timing` learns while playing how much later the camera sees a step than the player hears the music.

Tiles come from `Core/Analysis.swift`, which finds beats, bars and the parts of a song, and `Core/Choreographer.swift`, which writes phrases for them. The same song always gets the same steps.

## Tested

| Where                     | What                                                                                                                                                                          |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Any computer              | 21 tests of the core. Two play whole songs with drawn feet through the real detector and the score, one of them with slow and uneven feet. At most two steps may be missed, and every Freeze and Shuffle has to work. Still feet may not count as a step |
| Simulator, by itself      | Two whole songs at 60 pictures a second, one with the camera and drawn feet                                                                                                   |
| Simulator, tapped through | The first start, double tap and pinch, the tour, pause, the camera check, a song from Files, a video from Photos, search, shoes, settings, and the next stage after a whole song |

Not tested: **anything on a real iPhone**. That means the real camera, the delay of the real speaker, vibration, purchases, and adding a song or a video.

## Checklist for a real iPhone

1. Home: music plays and the soles walk on its beat. Double tap anywhere: nothing zooms.
2. Play with the feet. Lift each foot once: its side turns to color and a sole appears at the toes.
3. Play a stage. Are hits called late or early all the time? After a song, Settings shows the measured delay.
4. My music: add a file and a video.
5. Does it stay smooth after ten minutes, and does the phone get hot?

If steps are missed, ask for the floor, the shoes, the light and how far the phone was from the feet. A screen recording helps most.

## Pictures without a Mac

Every push plays two songs in a simulator and taps through the app like a player would (`Tests/TapTests`). The logs of **Play in the simulator** and **Tap through the app** have the pictures. The workflow **Pictures of the scene** draws only the printed parts and is done in a minute.
