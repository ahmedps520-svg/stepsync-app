# Step Sync in the App Store

The app works offline and brings every song along. Bundle ID: `site.mamar.stepsync`.

Prices, texts and legal pages here are proposals. **Have a lawyer read the [terms](https://projects.mamar.site/stepsync/terms.html) and the [privacy policy](https://projects.mamar.site/stepsync/privacy.html) before the release**.

## Once, in this order

1. **Agreements.** App Store Connect → Business: accept the Paid Apps agreement and add your bank and tax details. Without it the app shows no prices. To sell in the EU you also have to declare your trader status there.
2. **Bundle ID.** developer.apple.com → Identifiers → + → App ID `site.mamar.stepsync`, with In-App Purchase.
3. **App.** App Store Connect → Apps → + → New App, with that bundle ID and the name below.
4. **Pro.** Monetization → Subscriptions: group "Step Sync Pro" with the two subscriptions. In-App Purchases: the lifetime purchase and the continue. The IDs have to match exactly:

   | Product ID                         | Type                    | Proposed price |
   | ---------------------------------- | ----------------------- | -------------- |
   | `site.mamar.stepsync.pro.monthly`  | Auto-renewable, 1 month | $2.99          |
   | `site.mamar.stepsync.pro.yearly`   | Auto-renewable, 1 year  | $14.99         |
   | `site.mamar.stepsync.pro.lifetime` | Non-consumable          | $29.99         |
   | `site.mamar.stepsync.continue`     | **Consumable**          | $2.99          |

   The app reads names and prices from there, so a new price needs no new version. Until Apple offers Pro to the app, everything is open to everyone. Until Apple offers the continue, a lost song is simply over, except for the free one a day with Pro. For the continue, take the name “Continue”, the description “Go on right where you lost the song”, and a screenshot of the offer. The free limits are `freeSongs` and `freeOwn` in `StepSync/App/Profile.swift` and `free` in `StepSync/App/Tour.swift`.

5. **Key for uploads.** App Store Connect → Users and Access → Integrations → App Store Connect API → + with the role Admin. Save these as secrets of the repository `stepsync-app` ([Settings → Secrets and variables → Actions](https://github.com/ahmedps520-svg/stepsync-app/settings/secrets/actions)), one by one with **New repository secret**. Nobody can read them there afterwards, not even in a public repository. Never put them into a file or a chat:

   | Secret          | Value                                              |
   | --------------- | -------------------------------------------------- |
   | `ASC_KEY_ID`    | Key ID                                             |
   | `ASC_ISSUER_ID` | Issuer ID                                          |
   | `ASC_KEY`       | The whole content of the downloaded `.p8` file     |
   | `APPLE_TEAM_ID` | developer.apple.com → Membership details → Team ID |

## Every version

In `stepsync-app` on GitHub → [Actions](https://github.com/ahmedps520-svg/stepsync-app/actions) → **Step Sync to TestFlight** → Run workflow. It appears in TestFlight a few minutes after the run is done.

With a Mac you can also archive it in Xcode. `Config/StepSync.storekit` lets you test purchases in the simulator without paying.

Test on a real iPhone through TestFlight before you send it to review: camera, a full song, a song of your own, losing a song and continuing, a purchase, Restore purchases. Purchases in TestFlight cost nothing.

## Listing

**Name** (30 characters at most; "Step Sync fitness" and "StepSync - Step It Up" already exist, so the name alone is taken or confusing)

> Step Sync: Rhythm Game

**Subtitle** (30 at most)

> Step to real music

**Keywords** (100 at most)

> dance,feet,footwork,beat,camera,arcade,tap,steps,shoes,party,move,workout,songs,shuffle,own music

**Promotional text**

> 48 songs by real musicians, or your own music. Hold your iPhone above your feet and step to the beat.

**Description**

> Step on the beat, with your real feet.
>
> Hold your iPhone above your feet, or lean it against something on the floor. The camera turns every lift, stomp, slide and tap into a hit. No mat, no controller, no sensors.
>
> • 48 songs by real musicians, all on your iPhone, rated from one to four flames
> • Your own music: pick a song or a video, and the game makes the steps
> • Long holds, double steps, jumps, and stretches where you freeze or shuffle
> • Eight pixel places, each with a giant who dances along
> • A tour through all of them with a finale in each
> • Mistakes cost energy: the street turns red, the giant gets furious, and at zero the song is lost
> • Daily songs, missions and 13 pairs of shoes
> • Plays with fingers too, and works offline
>
> FREE
> Five songs a day, two places of the tour and two songs of your own. After a lost song you can buy a continue, but you never have to.
>
> STEP SYNC PRO
> As many songs as you like, every place, every song, any number of your own, and one free continue a day when you lose. Monthly, yearly or once forever.
>
> YOUR CAMERA
> The game finds your steps on your iPhone. It never records, sends or keeps video of you.
>
> Subscriptions renew automatically unless you cancel at least 24 hours before the period ends. Manage them in your Apple Account settings.
>
> Terms of Use: https://projects.mamar.site/stepsync/terms.html
> Privacy Policy: https://projects.mamar.site/stepsync/privacy.html

- **Category:** Games → Music, second: Casual
- **Privacy policy URL:** https://projects.mamar.site/stepsync/privacy.html
- **Support URL:** https://projects.mamar.site/stepsync/support.html
- **Copyright:** 2027 Mamar
- **Age rating:** answer every content question with None. Do not choose "Made for Kids": that category has extra rules, such as a parental gate before purchases, which the app does not have.
- **Screenshots:** the workflow **Screenshots for the App Store** takes them in full size. Only the one with the camera has to come from your iPhone. It is what makes the game special, so show it first.
- **Music rights:** if Apple asks, every song, its licence and its source are in `StepSync/Music/songs.json` and under Settings → Music credits.

## App Privacy answers

**Data Not Collected.** The app records nothing, sends nothing and has no server. `NSCameraUsageDescription` in `Config/Info.plist` and `StepSync/PrivacyInfo.xcprivacy` say the same.

## Notes for App Review

> Step Sync is a rhythm game played with the feet. To test without moving: choose “Fingers” above Play, then tap the left and right half of the screen.
>
> Camera mode: hold the phone flat above your feet, move each foot once, and the song starts. Frames are analyzed on the device and discarded.
>
> The consumable “Continue”: start any song with Fingers and do not tap. After ten to thirty missed tiles the song is lost, and the offer appears for five seconds. The timer stops while the payment sheet is open.
>
> The app never records, stores or uploads video. It has no server.
>
> Music: all songs are licensed by their artists, mostly under Creative Commons Attribution. Titles, licences and sources are under Settings → Music credits.
>
> No account is needed.
