# Changelog

This repository ships **three products** that share one protocol and one
codebase: **Talky iOS**, **macTalky** (macOS) and **Talky Android**. Each has its
own version line, so each has its own section below, newest first.

## The rules, and they are not optional

1. **Every change bumps the build number, in the same commit as the change.**
   `versionCode` on Android, `CURRENT_PROJECT_VERSION` on Xcode. A repair, a
   string, a colour, a comment: always. A build number raised later, on its own,
   no longer says which work it belongs to.
2. **The marketing version** (`versionName`, `MARKETING_VERSION`) goes up when
   the work actually reaches a person: an App Store or Google Play release.
3. **Nothing is released without an entry here first.** If it was worth shipping
   it is worth one line explaining what changes for whoever installs it.
4. Entries say **what changes for the user**, not what changed in the code.
   "Fixed a crash at startup" belongs here; "refactored the manager" does not.

Entries before this file existed have been reconstructed from the GitHub
releases and from the git history, so they are less detailed than what follows.

---

## Talky Android

### [1.8.7] (50) · sent to Google Play on 2027-01-01, replaces 1.8.6

- A public POC channel that only lets in people with a certificate is no longer offered again at every search. Talky has none,
  so it was refused each time: now it finds out once and leaves that channel out of the list for thirty days.
- Talky no longer risks freezing at the start on a phone where Google Play Services is slow to answer.

### [1.8.6] (49) · sent to Google Play on 2026-12-31, replaces 1.8.5

- The Pro page opens on the three plans and their prices, without scrolling: the big antenna that pushed them down is gone.
- The talk button reads as a sentence: "HOLD DOWN TO TALK". In twelve languages it said something like "hold, pressed, to
  talk".
- In Chinese, Japanese and Korean the last line of the CB and HF pages is no longer cut by the bar at the bottom.

### [1.8.5] (47) · sent to Google Play on 2026-12-31, replaces 1.8.4

- Whoever leaves the Google Play payment for the bank's app and comes back from the Talky icon finds the payment still
  open. It used to close, and the purchase was lost.

### [1.8.4] (46) · sent to Google Play on 2026-12-31, replaces 1.8.3

- After you open the Talky Pro page from a locked feature, Talky does not open it again by itself for two days. It could
  come back a couple of minutes later, on the next start.
- Talky no longer opens the Pro page by itself when Google Play has not answered yet or nothing can be bought. It showed
  "Can't buy right now" over the whole screen.
- If the prices do not load, the Pro page asks Google Play again while it is open. You had to close it and open it again.

### [1.8.3] (45) · sent to Google Play on 2026-12-31, replaces 1.8.2

- When two people talk at the same time you hear one at a time: the first live, the other in full right after. The two
  voices used to be cut into each other.
- Talky checks that a message really reached the other phone, when that phone has this version too.
- Phones are found and reached on a Wi-Fi without internet as well, and one that does not answer no longer blocks the search
  for the others.
- The walkie you switched off stays off when Android restarts Talky in the background.
- After a phone call the radio starts again. If the internet is missing it says so and restarts when it is back.
- Messages and rooms do not play over a phone call, and a room is no longer silent for good after headphones are unplugged.
- Confirming a Pro purchase with Google Play is tried again for a minute, so a bad moment of network cannot lead to a refund.
- Problems that do not close the app no longer go unseen: when a radio stays silent, a message does not leave or cannot be heard, the microphone gives nothing or a purchase fails, Talky
  reports the kind of fault, with no names, voices or rooms. Until now only crashes were reported.

### [1.8.2] (43) · replaces 1.8.1

- Turning the phone while the ads consent form was still loading could close Talky the first time you opened it. Fixed.
- Switching the walkie off, or changing channel, stops a message that is still playing. A long one went on to the end.
- Mute acts at once on a message that is playing.
- If you have Talky Pro, the ads consent form no longer appears when you open the app.
- One message can last up to 2 minutes. It was 10 seconds.
- The name on screen is the person you are hearing. With messages waiting, it showed the last one that arrived.
- A nearby phone that leaves the Wi-Fi without closing Talky drops out of the connected list after about 90 seconds.
- Cancelled, pending and already owned purchases are recorded, as on iPhone. Test builds and emulators no longer count as customers.
- Talky no longer closes by itself while opening, which could happen now and then.
- If the phone cannot give Talky a speaker for a moment, the voice is skipped and Talky
  stays open. The same goes for a far away radio receiver that sends impossible numbers.

### [1.8.1] (38) · on Google Play, sent for review on 2026-12-27, replaces 1.8

- Hear who's talking now: on HF and on CB one button looks through many receivers at once
  and stops where it recognises a human voice, in any language. When nobody is talking on
  CB it says so and offers the radio amateurs instead. The voice is recognised on the
  phone, nothing is recorded or sent anywhere.
- An animated guide for HF, CB and POC, in all 18 languages: what you hear, how Talky finds
  who is talking, how to read the screen, what each button does. It opens the first time
  you pick a band, then from the question mark button.
- 200 more radio stations, 535 in all, from 139 countries. Every country now has at least
  one station you can hear for free: before, 49 countries had only Talky Pro ones, Mexico
  among them. Mexico alone goes from 5 to 20, eight of them free.
- The list of countries follows the alphabet of your language, and in each country the
  free stations come first.
- The first radio you hear comes from your own country.
- Two stations that had gone silent, in India and Canada, play again.
- Hear the last message again: when a nearby Talky has spoken to you, a button under
  the talk button plays the message once more and says who it was. Free for everyone. The
  message stays in memory only and is gone when you close the app.

### [1.8] (34) · sent to Google Play review on 2026-12-27, replaces 1.7

- Write in private rooms too, for when you can't talk. A message instantly reaches
  everyone who is in the room, on iPhone, iPad, Mac and Android, and the button
  under the microphone shows the last one and how many you have not read.
- Messages are not stored: they reach who is there at that moment and disappear
  when you leave the room. Whoever bothers you can be muted or reported from
  their message.
- The message window stays open, with what you were writing, if the connection
  drops for a moment or the other person leaves.
- If the connection drops, Talky keeps trying to bring you back into the room for
  about two minutes. Before, ten seconds without a network left you out.
- The last messages stay in view above the keyboard, and a message over 500
  characters shows the count instead of being cut when sent.
- The sound display redraws only when the sound changes: a silent room no longer
  keeps the screen working for nothing.

### [1.7] (30) · sent to Google Play review on 2026-12-26, replaces 1.6

- When you are the only one in a private room, Talky now tells you what to do, in
  three steps with the invite button right there, instead of a silent screen.
- The invite is a normal web link. Whoever gets it can tap it in any chat, finds
  where to install Talky, and enters the room with one more tap.
- The rules and your name come up as soon as you enter a room, so the first press
  of the button already talks.
- An invite always opens its room, even if Android redraws the screen while Talky
  starts, and Talky Pro no longer comes up by itself over a room.

### [1.6] (29) · sent to Google Play review on 2026-12-26, replaces 1.5

- The welcome tour and the what's new sheet explain private rooms for the family:
  create one with Pro, send the invite, everyone joins for free and talks from
  anywhere, also with people on iPhone, Mac and Apple Watch.

### [1.5] (28) · not published yet

- With another phone or Mac connected, the walkie says "Connected (1)" instead of
  "Visible · searching".

### [1.5] (27) · sent to Google Play review on 2026-12-23, replaces build 26

- Pausing the radio from the notification shade, headphones or the car no longer
  closes the app.

### [1.5] (26) · sent to Google Play review on 2026-12-22, first version there

#### Added
- Same structure, screens and texts as on iPhone, in 18 languages, Arabic from
  right to left included, on phones and tablets.
- Talky Pro (weekly, yearly, forever) and the themes pack through Google Play,
  with the iPhone prices country by country.
- Private rooms that keep ringing with the app closed, live CB with SCAN, HF,
  widgets, a Quick Settings tile, propagation, recordings, themes.
- Ads through AdMob with Google's consent form, never for Pro users.

#### Changed
- Android 10 is enough now (it was 13).
- The walkie shows the name given to the phone, not the factory model code.
- On short screens the live spectrum gives up some height, so that the readings
  are no longer cut by the tab bar.

#### Fixed
- Changing language with the app open left the country of the station, the walkie
  status and the radio errors in the previous language.
- The selected segment in the header had a lighter rectangle behind the text.

### [1.4] (13)

#### Added (versionCode 6 to 11, with iOS and Mac 4.0)
- **Usage statistics and crash reports now actually arrive.** Until 1.3 the
  published APK was built with a placeholder Firebase configuration, so nothing
  was ever sent and nobody knew whether the Android app was used at all. The
  release APK is now built against a real Firebase project (Analytics and
  Crashlytics, the same anonymous events as on iPhone). The file in the
  repository stays a placeholder: a build from source sends nothing.
- **Write to me**, under the title: report a problem, suggest a feature or say
  hello by email (version, Android and model at the bottom). Same texts as the
  iPhone, in the 16 languages. The "rate Talky on Google Play" entry only shows
  up when the app was installed from Google Play: from the APK it led to a
  store page that does not exist.
- **Review request** with Google Play's in-app review, under the iPhone rules:
  only after 3 transmissions with someone connected, or 3 radio listens of 90
  seconds on 2 different days; once per version, at most every 120 days.
- **Relay between nearby phones**: a transmission hops through a third device
  running Talky and reaches further; retransmissions no longer mix into the
  voice of whoever is talking.
- Indonesian and Polish.
- Four duplicate stations replaced (same ids), and RTL 102.5 plays again.
- `versionCode` 13: three radio hosts no station uses any more are no longer
  allowed to stream over plain http. First build prepared for Google Play.

#### Removed
- 8 radio stations that no longer exist (same list as iOS 3.2 build 114). `versionCode` 4 → 5.

### [1.3] (4) · 2026-09-20

#### Fixed

- **The app no longer dies on startup.** On Android 16 the published 1.2 APK
  crashed before showing a single screen, taking the whole process down:
  `Unable to get provider androidx.startup.InitializationProvider`, caused by
  `Failed to create an instance of androidx.work.impl.WorkDatabase`. WorkManager
  is not something this app uses directly: it arrives with Firebase and Play
  Services Ads, and `androidx.startup` initialises it as the process starts.
  Room looks up its generated `_Impl` class **by name** at runtime, and R8 was
  renaming it away, because `proguard-rules.pro` had no keep rules at all.
  The rules are now in place.
  This only ever affected the **release** APK, the one people download: debug
  builds are not minified, so the fault was invisible during development and
  visible to everyone else.
- TALKY1 protocol and networking classes are kept unobfuscated, so a Crashlytics
  trace about a failed connection names the real class instead of `qn2`.

#### Changed

- **Minimum Android version is now 13 (API 33)**, up from Android 11 (API 30).
  Two versions forward: no decrepit systems kept alive, and in exchange runtime
  notification permission (`POST_NOTIFICATIONS`, API 33) and modern network and
  audio behaviour can be taken for granted without compatibility branches.
  Devices on Android 11 and 12 stay on 1.2, which is still downloadable.
- `versionCode` 3 → 4.

### [1.2] · 2026-08-20

#### Removed

- **The "Test Ad" banner.** A strip of Google advertising at the bottom of the
  main screen showing a fake ad, which never earned anything.
- **The consent form at first launch.** Talky asked permission to profile you
  for advertising that did not exist. There is nothing left to consent to.
- The advertising SDK is no longer initialised and no ads are fetched in the
  background: lighter startup, less traffic and battery.

Nothing else was removed: local-network push-to-talk, 343 radio stations,
password-protected private channels, and compatibility with iPhone, iPad and Mac
all stayed.

### [1.1] · 2026-08-02

#### Fixed

- Restored all catalogued HTTP radio stations through a domain-scoped network
  security policy; cleartext stays denied by default.
- Replaced nine unavailable or unreliable radio endpoints with verified HTTPS
  streams, keeping the 343-station catalogue intact.
- Fixed a crash when microphone permission is denied or audio capture fails.

#### Added

- Foreground service for background radio playback and peer connectivity.

### [1.0] · 2026-06-17 (beta)

First public release of the Android port, Kotlin and Jetpack Compose: push-to-talk
over the local network via NSD, the 343-station radio catalogue, Firebase
Analytics and Crashlytics. No Pro tier, no Live Activities, one base theme.

---

## macTalky (macOS)

### [4.7.5] (220, App Store build 313), with Talky iOS 4.7.5 · sent for review on 2027-01-01, replaces 4.7.4

- A public POC channel that only lets in people with a certificate is no longer offered again at every search. Talky has none,
  so it was refused each time: now it finds out once and leaves that channel out of the list for thirty days.

### [4.7.3] (213, App Store build 309), with Talky iOS 4.7.3 · sent for review on 2026-12-31, replaces 4.7.2

- When two people talk at the same time you hear one at a time: the first live, the other in full right after. The two
  voices used to be cut into each other.
- Talky checks that a message really reached the other phone, when that phone has this version too.
- A radio that sends only silence is recognised: Talky tries again and then says so.
- The radio and the live receiver no longer play one over the other.
- Crashes and problems that do not close the app are now reported, with no names, voices or rooms. The Mac app reported nothing.

### [4.7.2] (209), with Talky iOS 4.7.2 · replaces 4.7.1

- A long message sent by an iPhone or another Mac plays to the end. Talky stopped it about half way.
- Leaving or changing channel while Talky was still looking up a nearby phone could close it. Fixed.
- Stopping or changing a radio station could, now and then, close Talky. Fixed.
- A very long number typed as a CB frequency closed Talky. Now it says the frequency is wrong.
- A receiver or a room server that sends impossible numbers no longer closes Talky.
- A nearby phone that leaves the Wi-Fi without closing Talky drops out of the connected list after about 90 seconds.
- A purchase that waits for approval, such as Ask to Buy, now says so. Before, it looked cancelled.
- One message can last up to 2 minutes. It was 10 seconds.
- Switching to another app while holding the talk button or the space bar ends the message.
  Before, the microphone could stay open.
- Unplugging the headphones while someone is talking is safer: Talky checks that the sound
  output is there before playing.
- In Settings, "Talky for Android" opens Google Play instead of the GitHub releases,
  where there is nothing to download any more. macTalky itself is only on the Mac App Store.

### [4.7.1] (201, App Store build 304) · sent for review on 2026-12-27, replaces 4.7

- CB finds the voice for you. Tap "Hear who's talking now" on the CB band: Talky tries the
  channels on several real receivers at once, near you first and then where it is daytime,
  recognises a human voice in any language and stops there. When that person stops talking
  it looks for another one. If nobody is on CB, it says so and offers to search among
  radio amateurs instead.
- While it searches, a card says in plain words what is happening: where it is looking, who
  it found and how far away the receiver is, or what to do when nobody answers.
- The numbers under the spectrum no longer overlap when the view is wide.
- HF, CB and POC each have an animated guide, in all 18 languages. It opens the first time
  you choose the band, and again whenever you tap "How it works".
- A Brazilian station that was in the list twice has made room for 89 A Rádio Rock.
- 200 more radio stations, 535 in all, from 139 countries. Every country now has at least
  one station you can hear for free: before, 49 countries had only Talky Pro ones, Mexico
  among them. Mexico alone goes from 5 to 20, eight of them free.
- The list of countries follows the alphabet of your language, and in each country the
  free stations come first.
- The first radio you hear comes from your own country.
- Two stations that had gone silent, in India and Canada, play again.
- Hear the last message again: when a nearby Talky has spoken to you, a button under the talk button
  plays the message once more and says who it was. Free for everyone. The message stays
  in memory only and is gone when you close the app.

### [4.7] (198, App Store build 303) · sent for review on 2026-12-27, replaces 4.6

- Write in private rooms too, for when you can't talk. A message instantly reaches
  everyone who is in the room, on iPhone, iPad, Mac and Android, and the button
  under the microphone shows the last one and how many you have not read.
- Messages are not stored: they reach who is there at that moment and disappear
  when you leave the room. Whoever bothers you can be muted or reported from
  their message.
- The message window stays open, with what you were writing, if the connection
  drops for a moment or the other person leaves.
- If the connection drops, Talky keeps trying to bring you back into the room for
  about two minutes. Before, ten seconds without a network left you out.
- The last messages stay in view above the keyboard, and a message over 500
  characters shows the count instead of being cut when sent.

### [4.6] (195, App Store build 299) · sent for review on 2026-12-26, replaces 4.5

- When you are the only one in a private room, Talky now tells you what to do, in
  three steps with the invite button right there, instead of a silent screen.
- The invite is a normal web link. Whoever gets it can tap it in any chat, finds
  where to install Talky, and enters the room with one more tap.
- The rules and your name come up as soon as you enter a room, so the first press
  of the button already talks.

### [4.5] (194, App Store build 297) · sent for review on 2026-12-26, replaces 4.3.3

- A new page in the welcome tour explains private rooms for the family, where
  people can now also talk from an Apple Watch.

### (193), with Talky iOS (193) · unreleased

#### Fixed
- A very short message on a live channel or in a private room is heard at once.
  It used to stay silent and come out glued to the next one.
- A live channel that drops after working for a while reconnects by itself every
  time, not only the first.
- A server you reported while Talky was still looking for channels no longer
  comes back in the list.
- Free listening time is counted second by second instead of five at a time.

### [4.4] (192), with Talky iOS 4.4 · unreleased

#### Added
- "Listen now", on the first page and in HF: Talky looks near you for someone who
  is really talking on the amateur radio bands and tunes in. When they stop it
  finds someone else.
- An animated page shows how a Talky in the middle works as a bridge.
- Every day you can try the Talky Pro stations for 10 minutes.
- The Talky Pro page talks about what you were trying to use: SCAN, stations,
  private channels, rooms.
- With nobody nearby the walkie-talkie offers to invite someone or to hear who is
  talking on the radio right now.

#### Changed
- Live CB, shortwave and POC are free for 10 minutes a day instead of 5, and SCAN
  is included in those minutes.
- "Forever" is the first plan on the Talky Pro page.
- On the first launch macOS asks for the local network after the introduction,
  not on top of it.

#### Fixed
- The subscription renewal note on the Talky Pro page was cut off.
- Talky Pro stays on while Apple retries a failed renewal payment, on a new device
  with a slow connection, and right after buying the offer to stay.
- The offer to stay says "lower price" next to the two real prices, no longer
  "half price", which was not exact.
- Talky Pro is checked again every time Talky comes back to the front.

### [4.3.4] (184), with Talky iOS 4.3.4 · unreleased

- Pressing to talk no longer closes the app when the microphone changes rate at
  that moment, for example connecting Bluetooth headphones.
- Pro and the themes unlock at once after paying, even when the App Store takes a
  few seconds to list the purchase.

### [4.3.3] (181), with Talky iOS 4.3.3

#### Changed
- The first radio you hear is one from your country, no longer always the same
  Italian station.

#### Fixed
- **Radio stations that stayed silent play again.** All 335 were played one by
  one: 14 had a dead address, and more than 20 answered but sent Talky to an
  address it was not allowed to open (1LIVE, Rock Antenne, the Swiss stations,
  RTL2, Fun Radio). Four that closed for good made room for Power Türk, Italia
  Festival, Lounge Radio Ibiza and 181.fm Super 70s.
- Private rooms open only on Talky's own voice server, checked by its key: nobody
  can stand in between and take a room's invitation.
- "Near you" no longer shows Italian stations in countries Talky did not know,
  and now knows Taiwan, China, Hong Kong, Canada, Ireland and eleven more.

### [4.3.2] (177), with Talky iOS 4.3.2

Carries 4.3.1 too, which was prepared but never submitted for the Mac.

#### Added
- **Russian and Arabic**, on the Mac app and its widgets. In Arabic the interface
  reads right to left; the frequency display and the playback controls keep
  their usual layout. Talky now speaks 18 languages.
- **A question for whoever leaves Talky Pro.** After "No, thanks" on the
  half-price offer, one screen asks why, with ready answers and room for your
  own words. The answer opens in your mail app, like the "Write to me" forms:
  nothing leaves until you send it, and "Skip" closes the question.

#### Fixed
- A shortwave or CB receiver that accepts the connection and then says nothing
  no longer leaves Talky on "Connecting": after 12 seconds it moves to the next.
- The paywall asks the App Store again, up to three times, for a plan that did
  not arrive.
- Arabic labels are no longer letter-spaced: the letters of a word came apart.
- Algeria and Tunisia have their flag and their name in your language in the
  station list.

### [4.3] (168), on the Mac App Store

#### Added
- **Half price for whoever turned off renewal** of Talky Pro yearly, for one
  year, at most once every 7 days and never in the first session.

### [4.1.2] (160), sent for review on 18 November 2026

First Mac release after 4.0.1: it carries the 4.1.1 entry below.

#### Changed
- **Talky Pro yearly costs less and has no free trial**: 9.99 USD (was 17.99),
  bought directly. Set on App Store Connect on 18 November, in force from the
  20th; whoever subscribed at the old 8.99 keeps that price. The store text no
  longer mentions a trial.

### [4.1.1] (was 4.1, Xcode Cloud build 229), never submitted, folded into 4.1.2

#### Added
- **Thank you**, in Settings › About next to "Write to me": the people who made
  Talky better and what they did, with a link to where they did it. Same list as
  the README.

### [4.0.1] (Xcode Cloud build 221), in review since 12 November 2026

#### Fixed
- **Talky no longer logs in to public Mumble servers while searching for POC
  channels.** The search used to enter up to 48 servers of the public list and
  leave at once, which their operators saw as a stream of connections
  ([#12](https://github.com/andreapianidev/WalkieTalkie/issues/12), thanks to
  @pilot51). It now asks each server how many people it has with Mumble's
  connectionless ping, the one the official client uses for its server list,
  and connects only to the server you choose.

#### Changed
- **The POC list shows servers**, with how many people are online. Pick one
  and Talky enters its busiest channel. Nothing connects by itself any more:
  not on opening POC, and not when a server fails.
- **SCAN is CB only.** On POC it meant entering and leaving one public server
  after another.

### [4.0] (146), withdrawn from review on 12 November 2026 and shipped as 4.0.1

Same version number as the iPhone from now on: 2.1.1 was renamed 4.0 before it
shipped, so the 2.1.1 entry below is part of 4.0 too.

#### Added
- **Private rooms** and **talking on POC** from the Mac, in the Live panel, with
  the same rules, Safety menu and room codes as the iPhone. Reporting a channel
  opens a prefilled email.
- **Relay between nearby devices**, and the iPhone now finds the Mac by itself.
- **Widgets and controls:** My Radios, Now Playing, CB channel 19 in Control
  Center.
- **The whole interface in 16 languages.** Outside onboarding the Mac was
  English only; Indonesian and Polish added.
- **Write to me** in Settings.

#### Changed
- Paywall with **Forever** as a third option, scrolling, with Terms and Privacy
  always visible.

#### Fixed
- Radio errors were shown in Italian in every language.
- RTL 102.5 plays again (build 145).

### [2.1.1] (125), unreleased

#### Changed in (125)
- The Terms of Use and Privacy Policy links in the paywall open the new pages
  on www.andreapiani.com/talky/, rewritten to describe what the app does today.

### [2.1] (124), in review since 4 November 2026 (App Store build 158)

#### Fixed in (124)
- Opening CB from the Channel widget showed the HF list and an HF station
  name next to the CB frequency: the live view now follows the band the
  receiver is on.
- The window can no longer be made so narrow that the sidebar is cut off
  (minimum 1100 x 640).

#### New in (120)
- **Onboarding redone**, 5 pages in 14 languages: live CB, HF and POC first,
  then the walkie-talkie, network and microphone, the 330+ stations (it said
  343 from 50+ countries) and the desktop widgets.

#### Fixed in (119)
- Radio list and Now Playing show each station's country in the Mac's
  language instead of Italian.

#### New in (116)
- **The Pro panel says what you have.** The paywall lists the same features in
  every language (live bands without the daily limit, widgets, all stations,
  private channels, themes, iPhone + iPad + Mac). For a Pro user the TALKY PRO
  badge in the sidebar now opens it, with what each feature does and where the
  widgets are.

#### New in (114)
- **Widgets on the Mac desktop**: Channel, Propagation (small, medium, large)
  and Sun & bands, the same as iOS. A click opens Talky on the band.
- The station list keeps itself clean, and 8 dead stations are gone, as on
  iOS 3.2 (114).

#### New in (113)
- HF and CB show the spectrum of the received audio until the receiver's
  waterfall arrives, as on iOS 3.2 (113).

#### New in (112)
- The world radio and POC show what you are listening to as equalizer bars,
  same as iOS 3.2 (112).

#### Fixed in (111)
- The receiver's spectrum no longer waits for ever: Talky moves to a receiver
  that sends it, follows the proxy.kiwisdr.com redirects and says when no
  receiver sends one. Same fix and same measurements as iOS 3.2 (111).


#### New in (106)
- **Spectrum and waterfall** of the receiver on HF and CB, with the CB
  channel numbers on the scale and the signal's margin over the noise.
- **5 free minutes of live radio a day**, then Talky Pro.
- The receiver is chosen near you from your time zone: from the Canary
  Islands the app picked one in France, 2,300 km away.
- Onboarding: a page on live radio, in 14 languages.


#### New
- **CB 27 MHz** in the Live receiver: all 40 channels, the DX area above
  channel 40 with the calling frequency 27.555 USB, channel step, 1 kHz fine
  tuning, AM/FM/LSB/USB, a frequency you can type.
- **SCAN on CB** (Talky Pro): stops while someone transmits, moves on 3 s
  after.
- **Automatic squelch**: the hiss stays muted between transmissions.

#### Fixed before release (105)
- **The squelch no longer cuts AM and FM stations mid sentence.** After 4
  seconds of talking it took the station for a silent carrier and muted it
  for the rest of the transmission. It now tells voice from hiss by the audio,
  and opens again when someone talks over a carrier it had muted.
- **SCAN on CB stops on a noisy channel only on the first pass**, and moves on
  as soon as it hears that it is only noise, instead of waiting 7 seconds on
  every pass.

### [2.0] (112), 2026-10-16

#### New
- **Live receiver**: real HF shortwave from public KiwiSDR receivers and real
  POC channels from public Mumble servers, listen only.

#### Removed
- All recorded and simulated audio (fake frequencies, white noise).

### [1.1.4] · current

Version train opened after 1.1.3 went on sale.

### [1.1.3] and earlier 1.1.x

- The Now Playing panel stopped announcing radio streams as "FM", which they are
  not.
- Streaming playback, half-duplex push-to-talk and link recovery reworked (1.1.0).

### [1.0] · 2026-08-02

First macOS release, native, macOS 26+. Push-to-talk with the TALK key or the
space bar, auto-discovery of iPhone, Android and Mac peers over
[TALKY1](docs/TALKY1.md), the 343-station radio, a tactical Metal console with
five backdrops, private password channels, onboarding in 14 languages.
Sandboxed, no ads, no tracking.

---

## Talky iOS

### [4.7.5] (220, App Store build 312), with macTalky 4.7.5 · sent for review on 2027-01-01, replaces 4.7.4

- A public POC channel that only lets in people with a certificate is no longer offered again at every search. Talky has none,
  so it was refused each time: now it finds out once and leaves that channel out of the list for thirty days.

### [4.7.3] (212, App Store build 308), with macTalky 4.7.3 · sent for review on 2026-12-31, replaces 4.7.2

- When two people talk at the same time you hear one at a time: the first live, the other in full right after. The two
  voices used to be cut into each other.
- Talky checks that a message really reached the other phone, when that phone has this version too.
- A radio that sends only silence is recognised: Talky tries again and then says so, instead of showing it as playing.
- Apple Watch: letting go of the talk button always ends the message, even if the iPhone's answer is lost on the way, and a
  radio that falls or stays silent on the wrist says so.
- The radio uses the phone's music output, as it should. iOS was refusing the setting at every start, and the radio stayed on
  the walkie's output, which is made for calls: Bluetooth speakers and headphones could sound worse or stay silent.
- Problems that do not close the app no longer go unseen: when a radio stays silent, a message does not leave or cannot be heard, the microphone gives nothing or a purchase fails, Talky
  reports the kind of fault, with no names, voices or rooms. Until now only crashes were reported.
- Apple Watch: a phone call or a headphone change just as a room message starts can no longer close Talky on the wrist.

### [4.7.2] (209), with macTalky 4.7.2 · replaces 4.7.1

- The talk button opens the microphone as soon as you touch it. iOS held the touch back for up to 0.8 seconds,
  and the first word could be lost.
- Leaving Talky while still holding the talk button sends what you said. About half the times it was lost.
- After a phone call or unplugged headphones cut a message short, the name of who was talking no longer stays on screen.
- Switching the walkie off, or changing channel, stops a message that is still playing.
- "Discover Talky Pro" in the live radio menu waits for the menu to close before opening the page.
- Leaving or changing channel while Talky was still looking up a nearby phone could close it. Fixed.
- Stopping or changing a radio station could, now and then, close Talky. Fixed.
- A very long number typed as a CB frequency closed Talky. Now it says the frequency is wrong.
- A receiver or a room server that sends impossible numbers no longer closes Talky.
- When a nearby Android or Mac closed Talky, the iPhone kept showing it as connected and did not call it again.
  Now it drops out at once, and Talky calls it back if it is still nearby.
- A purchase that waits for approval, such as Ask to Buy, now says so. Before, it looked cancelled.
- Letting go of the talk button could, rarely, close Talky while it was still writing your voice. Fixed.
- The Pro page no longer tries to open behind the HF, CB and POC guide, where it never appeared. When it cannot open, the reason is recorded.
- Yearly plans bought from the come-back offer are now counted as revenue in Firebase.
- First-time tips come one at a time, and no longer cover the switch between WalkieTalkie and World Radio.
- The first-time tip "Now hold here" no longer covers the talk button. It took the touch, so nothing was sent.
- One message can last up to 2 minutes and arrives whole. Between two iPhones only 30 seconds
  were heard, and an Android phone or a Mac got the first 11.
- While you hear someone, the walkie shows who is talking, as on Android. It only said that a message was arriving.
- With messages waiting, the name is the person you are hearing, not the last one that arrived.
- When the 2 minutes are over, Talky sends what you said by itself.
- If something interrupts you while you hold the talk button (Control Center, a system alert,
  another app), the message ends there and is sent. Before, the microphone could stay open.
- Control Center or a system alert no longer drops the link with an Android phone or a Mac.
- Unplugging the headphones while someone is talking is safer: Talky checks that the sound
  output is there before playing.
- Purchases are reported to Firebase as revenue. Until now Firebase only counted
  renewals, so its figure was far below what the App Store paid. Nothing changes
  for the user.

### [4.7.1] (201, App Store build 304) · sent for review on 2026-12-27, replaces 4.7

- CB finds the voice for you. Tap "Hear who's talking now" on the CB band: Talky tries the
  channels on several real receivers at once, near you first and then where it is daytime,
  recognises a human voice in any language and stops there. When that person stops talking
  it looks for another one. If nobody is on CB, it says so and offers to search among
  radio amateurs instead.
- While it searches, a card says in plain words what is happening: where it is looking, who
  it found and how far away the receiver is, or what to do when nobody answers.
- The numbers under the spectrum no longer overlap when the view is wide.
- HF, CB and POC each have an animated guide, in all 18 languages. It opens the first time
  you choose the band, and again whenever you tap "How it works".
- A Brazilian station that was in the list twice has made room for 89 A Rádio Rock.
- 200 more radio stations, 535 in all, from 139 countries. Every country now has at least
  one station you can hear for free: before, 49 countries had only Talky Pro ones, Mexico
  among them. Mexico alone goes from 5 to 20, eight of them free.
- The list of countries follows the alphabet of your language, and in each country the
  free stations come first.
- The first radio you hear comes from your own country.
- Two stations that had gone silent, in India and Canada, play again.
- Hear the last message again: when a nearby Talky has spoken to you, a button under the talk button
  plays the message once more and says who it was. Free for everyone. The message stays
  in memory only and is gone when you close the app.

### [4.7] (198, App Store build 302) · sent for review on 2026-12-27, replaces 4.6

- Write in private rooms too, for when you can't talk. A message instantly reaches
  everyone who is in the room, on iPhone, iPad, Mac and Android, and the button
  under the microphone shows the last one and how many you have not read.
- Messages are not stored: they reach who is there at that moment and disappear
  when you leave the room. Whoever bothers you can be muted or reported from
  their message.
- The message window stays open, with what you were writing, if the connection
  drops for a moment or the other person leaves.
- If the connection drops, Talky keeps trying to bring you back into the room for
  about two minutes. Before, ten seconds without a network left you out.
- The last messages stay in view above the keyboard, and a message over 500
  characters shows the count instead of being cut when sent.

### [4.6] (195, App Store build 298) · sent for review on 2026-12-26, replaces 4.5

- When you are the only one in a private room, Talky now tells you what to do, in
  three steps with the invite button right there, instead of a silent screen.
- The invite is a normal web link. Whoever gets it can tap it in any chat, finds
  where to install Talky, and enters the room with one more tap.
- The rules and your name come up as soon as you enter a room, so the first press
  of the button already talks.
- Apple Watch: every message says what to do next. With no room open it explains
  how to talk from far away, after the microphone question it says to hold the
  button again, and with a room open the watch goes straight to the button.
- Apple Watch: the list of stations is sent once, not again at every message.
- Talky Pro no longer comes up by itself over a room.

### [4.5] (194, App Store build 296) · sent for review on 2026-12-26, replaces 4.4

- Private rooms on Apple Watch: hold the button on your wrist to talk into the
  Watch, and hear the others from its speaker. The iPhone stays connected nearby.
  With the Watch app closed the voice comes from the iPhone, as before.
- The Watch shows the room code, how many people are in and who is talking.
- The talk button on the Watch no longer stays pressed when you change page or
  lower your wrist.
- The welcome tour and the what's new sheet explain the family channel.

### (193), with macTalky (193) · unreleased

#### Fixed
- A very short message on a live channel or in a private room is heard at once.
  It used to stay silent and come out glued to the next one.
- A live channel that drops after working for a while reconnects by itself every
  time, not only the first.
- A server you reported while Talky was still looking for channels no longer
  comes back in the list.
- Free listening time is counted second by second instead of five at a time.

### [4.4] (192, App Store build 294) · sent for review on 2026-12-25

#### Added
- "Listen now", on the first page and in HF: Talky looks near you for someone who
  is really talking on the amateur radio bands and tunes in. No sign-up and no
  permissions. When they stop it finds someone else.
- A guide to the first connection: it puts Talky on the other phone, looks for
  it, checks Local Network, Wi-Fi, Bluetooth and volume by itself, says what is
  wrong and how to fix it, and ends with a voice test in both directions.
- An animated page shows how a Talky in the middle works as a bridge.
- Every day you can try the Talky Pro stations for 10 minutes. After that a free
  station takes over, unless you go Pro.
- The Talky Pro page talks about what you were trying to use: SCAN, stations,
  screen off, private channels, recordings, sleep timer, equalizer.

#### Changed
- The introduction is four short animated pages instead of eight.
- "I'm on my own" keeps the live voice playing and asks for no permission: microphone
  and Local Network are requested when you open the walkie-talkie.
- The consent form for ads comes after the introduction, not on top of it.
- Live CB, shortwave and POC are free for 10 minutes a day instead of 5, and SCAN
  is included in those minutes.
- With nobody nearby the walkie-talkie no longer shows red warnings: it offers to
  connect another phone or to hear who is talking right now.
- "Forever" is the first plan on the Talky Pro page.

#### Fixed
- Talky Pro stays on while Apple retries a failed renewal payment, on a new device
  with a slow connection, and right after buying the offer to stay.
- The offer to stay says "lower price" next to the two real prices, no longer
  "half price", which was not exact.
- In dark mode "Try again", "Send the link" and other main buttons were white text
  on white.

### [4.3.4] (185) · unreleased

- Talky no longer crashes a couple of seconds after opening, or when it comes
  back to the foreground, while phones nearby appear and disappear.
- Closing Talky from the app switcher no longer counts as a crash.
- Nearby phones are searched for as soon as the app opens, not 3 seconds later.

### [4.3.4] (184, App Store build 293) · sent for review on 2026-12-23

- Pressing to talk no longer closes the app when the microphone runs at another
  rate than 48 kHz, for example with Bluetooth headphones. Same for private
  rooms.
- The voice arrives at the right speed whatever headphones the two phones use,
  Android included.
- Pro and the themes unlock at once after paying, even when the App Store takes a
  few seconds to list the purchase.
- When someone talks from Android or a Mac, the iPhone shows who it is, keeps the
  message in the history and sends the notification, as it already did between
  iPhones.

### [4.3.3] (181), with macTalky 4.3.3

#### Changed
- **"I'm on my own" now starts a radio from your country**, at the end of the
  introduction. It used to open the CB, which is silent until somebody talks.
  Where Talky has no free station of that country, it starts one in a close
  language or music that works anywhere; if a station does not play within eight
  seconds, the next one starts.

#### Fixed
- **Radio stations that stayed silent play again.** All 335 were played one by
  one: 14 had a dead address, and more than 20 answered but sent Talky to an
  address it was not allowed to open (1LIVE, Rock Antenne, the Swiss stations,
  RTL2, Fun Radio). Four that closed for good made room for Power Türk, Italia
  Festival, Lounge Radio Ibiza and 181.fm Super 70s.
- Private rooms open only on Talky's own voice server, checked by its key: nobody
  can stand in between and take a room's invitation.
- The history of what you received is still there after you restart Talky.
- History and recordings show the real length, no longer about six times longer,
  and "5 min ago" in the language of the app instead of always Italian.
- The recordings page promises only what it does: it keeps your own
  transmissions, never the voices of others.
- "Near you" no longer shows Italian stations in countries Talky did not know,
  and now knows Taiwan, China, Hong Kong, Canada, Ireland and eleven more.
- The Talky Pro page no longer comes back seconds after you close it. The page
  opened with the wrong origin, so Talky took it for a failed opening and tried
  again.

### [4.3.2] (177), with macTalky 4.3.2

#### Added
- **Russian and Arabic**, on iPhone, iPad, Apple Watch and widgets. In Arabic the interface
  reads right to left; the frequency display and the playback controls keep
  their usual layout. Talky now speaks 18 languages.
- **A question for whoever leaves Talky Pro.** After "No, thanks" on the
  half-price offer, one screen asks why, with ready answers and room for your
  own words. The answer opens in your mail app, like the "Write to me" forms:
  nothing leaves until you send it, and "Skip" closes the question.

#### Fixed
- A shortwave or CB receiver that accepts the connection and then says nothing
  no longer leaves Talky on "Connecting": after 12 seconds it moves to the next.
- Algeria and Tunisia have their flag and their name in your language in the
  station list.

### [4.3.1] (173), on the App Store

#### Fixed
- **Buying Talky Pro is more reliable.** When the App Store returned only some
  of the plans, the missing one stayed on "..." for the whole session. Talky now
  asks again up to three times, and the selected plan always has a price.
- **No "microphone permission required" before iOS has asked.**
- The text of the talk button stays inside the circle in Polish and Malay.

### [4.3] (168), on the App Store

#### Added
- **Pairing that retries by itself.** An invite without an answer is sent again
  up to three times, and Explore shows the step each phone is at. If it still
  fails, a card says why and what to check.
- **Half price for whoever turned off renewal** of Talky Pro yearly, for one
  year, at most once every 7 days and never in the first session.

#### Changed
- No opening ad in the session of the installation.

#### Fixed
- The app no longer closes after a while alone in Explore, and the first phone
  found shows up at once.

### [4.2] (Xcode Cloud build 251), sent for review on 18 November 2026

Replaces 4.1.2 in the review queue, so it carries the 4.1.2 entry below too.

#### Changed
- **Etere.AI opens inside Talky.** The link in Settings and above the tab bar
  now shows the App Store page without leaving the app, so you can download it
  and go back to what you were listening to. Without a connection it falls back
  to the App Store.
- **The paywall remembers a no.** Whoever closed it twice without buying finds
  **Forever** selected the third time, in place of the yearly plan.

### [4.1.2] (Xcode Cloud build 248), withdrawn from review on 18 November 2026 and shipped as 4.2

No change inside the app: the version exists to correct the store text.

#### Changed
- **Talky Pro yearly costs less and has no free trial**: 9.99 USD (was 17.99),
  bought directly. Set on App Store Connect on 18 November, in force from the
  20th; whoever subscribed at the old 8.99 keeps that price. The paywall reads
  price and offer from StoreKit, so it follows by itself. The store text no
  longer mentions a trial.

### [4.1.1] (Xcode Cloud build 246), on the App Store

Apple closed the 4.1 train when 4.1 went on sale (build 237), so the build with
this change was refused as 4.1 and ships as 4.1.1.

#### Changed
- The link to another app of mine, in Settings and above the tab bar, now goes
  to **Etere.AI**, the shortwave receiver for iPhone and Mac, in place of the
  Peak altimeter. Texts in the 16 languages.

### [4.1] (Xcode Cloud build 237), on the App Store

#### Added
- **Talky on the Apple Watch** (watchOS 10+), asked for by
  [@yao89](https://github.com/yao89) in
  [#11](https://github.com/andreapianidev/WalkieTalkie/issues/11). Three pages:
  - **Radio**: the iPhone's stations play on the wrist with Bluetooth
    headphones or a speaker, favourites first. Pro stations need Talky Pro.
  - **Walkie**: hold the key on the Watch and the iPhone transmits with its
    microphone, on the same channel and to the same devices.
  - **Bands**: Kp, solar flux and which bands are open now, from NOAA data
    (Talky Pro), plus a complication for the watch face.
  The walkie-talkie without internet stays on the iPhone: watchOS has neither
  Multipeer nor Bonjour.
- **Thank you**, in Settings next to "Write to me": the people who made Talky
  better and what they did, with a link to where they did it.

### [4.0.1] (Xcode Cloud build 222), withdrawn from review on 12 November 2026 and shipped as 4.1

#### Fixed
- **Talky no longer logs in to public Mumble servers while searching for POC
  channels.** The search used to enter up to 48 servers of the public list and
  leave at once, which their operators saw as a stream of connections
  ([#12](https://github.com/andreapianidev/WalkieTalkie/issues/12), thanks to
  @pilot51). It now asks each server how many people it has with Mumble's
  connectionless ping, the one the official client uses for its server list,
  and connects only to the server you choose.

#### Changed
- **The POC list shows servers**, with how many people are online. Pick one
  and Talky enters its busiest channel. Nothing connects by itself any more:
  not on opening POC, and not when a server fails.
- **SCAN is CB only.** On POC it meant entering and leaving one public server
  after another.

### [4.0] (146), on the App Store

One version number for iPhone and Mac from now on: 3.2.2 was renamed 4.0 before
it shipped, so everything listed under 3.2.2 below is part of 4.0 too.

#### Added
- **Private rooms.** Open a room, share its 8-character code (or the invite
  link `talky://room/CODE`) and talk with friends far away, over the internet.
  Opening a room is Talky Pro, joining with a code is free, and minutes spent in
  a room do not count against the free daily minutes. Rooms live on our own
  Mumble server; only people with the code can enter, and empty rooms are
  removed after 24 hours.
- **Apple Push to Talk in rooms (Pro).** The room becomes a system channel:
  the blue pill, controls on the Lock Screen, and incoming voice even with Talky
  closed.
- **Talking on POC.** Public POC channels were listen only; now you can talk
  where the server allows it. The first time you accept the rules and choose
  the name others see. Safety, under the talk button, mutes a person or reports
  the channel, and a reported server is no longer suggested.
- **Relay between nearby phones.** A transmission hops through a third device
  running Talky (iPhone, Mac or Android) and reaches further. Older versions
  ignore the extra fields (see [TALKY1](docs/TALKY1.md), section 6b).
- **Pairing help.** If nobody shows up on Explore after 20 seconds, Talky says
  what to check (Wi-Fi and Bluetooth, same channel, distance, Local Network
  permission), shows a red card when Local Network is denied, and offers an
  invite QR code or link to install Talky on the other phone. Meanwhile it
  suggests listening to live CB.
- **Write to me** in Settings, and a review request from the radio as well.
- **Widgets and controls:** My Radios with play and stop from the Home Screen,
  Now Playing with the song title, Walkie on my channel and My favourite radio in
  Control Center.
- **Indonesian and Polish**, 16 languages in total. Live Activities now speak
  all 16 (they had 5, and Simplified Chinese got Traditional).

#### Changed
- The paywall shows **Forever** (pay once) as a third option with the same
  weight as weekly and yearly, with the comparison read from StoreKit. Whoever
  owns it no longer sees the subscriptions.
- Onboarding says up front that the walkie needs Talky on both phones, asks for
  one permission (the microphone), then asks whether you have a friend nearby or
  are on your own (that one starts live CB). Notifications are asked only after
  something worked, not at launch.
- People you accepted once reconnect without a new request; a declined device
  stays quiet for 10 minutes; simultaneous invitations queue instead of getting
  lost.
- The bottom bar is measured instead of fixed: Settings and the talk button are
  no longer covered on short screens.
- "Open source" in Settings is now "Source code": the licence is not open
  source in the OSI sense ([LICENSE](LICENSE), [TRADEMARK.md](TRADEMARK.md)).

#### Fixed
- The iPhone now calls Macs and Android phones by itself (TALKY1 discovery had
  no run loop and found nobody).
- A short tap or an interrupted gesture never leaves the microphone on.
- RTL 102.5, the default station, plays again (its old stream stopped
  answering, build 145). Four duplicate stations replaced, same ids so favourites
  keep working.

### [3.2.2] (127), unreleased

#### Changed in (127)
- Version number 3.2.2, because 3.2.1 is out: approved on 4 November 2026.

### [3.2.1] (126), approved 4 November 2026 (App Store build 167)

#### Changed in (126)
- Version number 3.2.1, because 3.2 is out: approved on 4 November 2026.

#### Fixed in (125)
- Connecting to another device no longer sends that device's name to the
  usage statistics. The name of a phone is usually the name of its owner, who
  never agreed to anything.

#### Changed in (125)
- The Terms of Use and Privacy Policy links in the paywall and in the Themes
  Pack sheet open the new pages on www.andreapiani.com/talky/, in Italian and
  Spanish when the app is in those languages, English otherwise.

### [3.2] (124), approved 4 November 2026 (App Store build 157)

#### Fixed in (124)
- Onboarding titles and notes no longer end in "..." on smaller iPhones: in
  Chinese, Thai, Italian, Japanese, Turkish and Vietnamese they wrap and the
  page scrolls (checked on all 8 pages in 14 languages on iPhone 17e).

#### Changed in (123)
- On wide screens the spectrum, waterfall and level bars take all the free
  height, and the controls sit in the middle of their panel. iPad in portrait
  keeps one column with a big screen; two panels when the screen is wider than
  tall or when iPhone Duo has a hinge.

#### New in (122): iPhone Duo and iPad
- **Two-panel radio** on wide screens (the inner display of iPhone Duo, iPad):
  the control head on one side (mode, status, bands, frequency display, keys),
  the screen on the other (spectrum and waterfall, level bars, or the
  push-to-talk key). On iPhone Duo the gap between the panels is the hinge,
  read even when the phone is open flat, so nothing moves when you fold it and
  no key sits on the crease. Folded on a table (horizontal hinge), the screen
  goes above and the keys below.
- Compact layout decided by the app's window, not the main screen: iPhone Duo
  has two displays.
- The ad banner takes the width of its container (it changes when you open
  and close iPhone Duo).
- Sheets use NavigationStack (NavigationView on iOS 15).
- Tab bar labels stay on one line on the narrower outer display.

#### Fixed in (121)
- **iPad**: the main screen no longer stretches the phone layout across the
  whole display. The radio keeps its size, centred, and the spectrum,
  waterfall and level bars grow taller to use the space.

#### New in (120)
- **Onboarding redone**, 8 pages in 14 languages: live CB, HF and POC come
  second (with a sketch of the spectrum and waterfall), then the world radio
  with the real switch (it showed "WT / FM", and there is no FM), a new page on
  the widgets, then the walkie-talkie pages.

#### Fixed in (119)
- Radio: the country of a station is shown in your language ("Germany",
  "Allemagne", "ドイツ"), not always in Italian ("Germania"). Search finds it
  both ways.

#### New in (118)
- The app is called **Talky** under its icon on iPhone and iPad, as on the Mac
  and on the App Store (it said "Walkie Talkie").

#### New in (116)
- **"Your Talky Pro".** Right after buying, the paywall turns into a page with
  everything Pro unlocks, what it does and where to find it (Settings ›
  Personalization, or the widget gallery). It opens again from Settings,
  "What your Pro includes". 14 languages.
- The paywall list now matches that page, item for item, and adds the widgets
  and the iPhone + iPad + Mac line.

#### Fixed in (115)
- Radio bars no longer go dark between HLS segments (BBC and the other HLS
  streams arrive in 6-10 second blocks).

#### New in (114)
- **The station list keeps itself clean.** A station that fails to start
  twice in a row is hidden for seven days, then gets another chance; one
  successful play resets it. Closed stations disappear without waiting for
  an app update, and stations blocked in a country (the Australian ones
  outside Australia) disappear only for whoever cannot receive them.
- Removed 8 stations that no longer exist (404, 400 or no answer, checked
  on 3 Nov 2026): Retro FM Estonia, Prambors FM, Cubania Radio, Deep House
  Lounge, RTL 102.5 Best, Ocean 89, ZFB Power 95, Melody FM Malaysia.
  335 stations remain, on iOS, Mac and Android.

#### New in (113)
- **HF and CB always show a spectrum.** Many KiwiSDRs accept one connection
  per address, and the waterfall is refused when the audio has taken it
  (measured: whichever connects first, audio or waterfall, gets the slot).
  Until the receiver's waterfall arrives, and if it never does, the screen
  shows the spectrum of the audio being received, as bars, marked "Audio
  spectrum" (Etere's audio scope idea); Talky keeps looking for a receiver
  with a waterfall meanwhile.
- **Widgets.** Propagation now also comes small (Kp, flux, flare class, the
  four bands), shows the G storm scale, the X-ray flare class and, in the
  large size, NOAA's Kp forecast for the next 24 hours; the last reading is
  kept for when the phone is offline (from Etere's propagation widget).
  New *Sun & bands* (Pro): next sunset or sunrise where you are, the best
  band now and the bands after the next change, small, medium and Lock
  Screen. The free *Channel* widget also goes on the Lock Screen. New
  Control Centre button (iOS 18) that opens Talky on CB 19.
- The world radio: a stream whose address ends in .m3u8 but sends plain MP3
  now shows its bars too.

#### New in (112)
- **The world radio screen shows what you are listening to, as equalizer
  bars** (24 LED columns, plus the level of the last six seconds), lined up
  with what the player is playing. The radio player gives no samples of a
  live stream, so Talky reads the same stream a second time and decodes it
  (decoder ported from Etere), MPEG-TS and AAC HLS segments included. It
  runs only while the radio plays with the app in front: in the background
  and on pause it uses no data. The "this stream cannot be read" caption
  is gone.
- **POC has the same bar display** of the voice coming from the channel, with
  who is talking, in place of the speaker dot grid.

#### Fixed in (111)
- **The spectrum stayed on "waiting" for ever on many receivers, in every
  country.** Most public KiwiSDRs give audio to 8 listeners but the waterfall
  to only 3 (709 of 840 in the public list are `rx8.wf3`): whoever arrives
  later gets sound and no spectrum, often without being told. Measured near
  the top download countries (Taipei, New York, Los Angeles, Berlin, Toronto,
  Hong Kong, London, Paris, Sao Paulo, Rome, Sydney): 25 of the 55 nearest
  receivers sent the waterfall, and every city had at least one among its
  nearest five. Talky now waits 6 seconds for the spectrum, then moves to
  the next receiver by itself (up to three times), remembers for six hours
  which receivers sent none, and says so when none of them does.
- **Receivers behind proxy.kiwisdr.com were skipped after a 10 second
  timeout.** They answer with a redirect to `proxy2` that the WebSocket did
  not follow, and in the US, Germany, the UK, Hong Kong and Australia they
  are often the nearest ones. The redirect is now followed.

#### Correction
- The (110) notes below said the radio waveform works "on 317 of the 344
  stations". It was never measured, and it was wrong: the audio tap that
  build used receives no samples from any live stream, HLS or not (measured
  on 20 stations; the same tap works on local files). It is being replaced.

#### In (110)

#### New
- **Widgets.** Free: *Talky channel*, your favourite channel (CB 19, CB 9,
  DX 27.555, VOLMET, 40 m, 20 m, WWV) on the walkie display with whether its
  band is open now; a tap opens Talky already tuned. Talky Pro:
  *Propagation* (medium and large) with solar flux, Kp and radio blackouts
  from NOAA SWPC, an open/weak/closed estimate for 11 m CB, 20, 40 and 80 m
  where you are, day or night, and the Kp of the last 24 hours; *Band
  conditions* on the lock screen (Kp gauge, 11 m line, inline).
- **The radio has its own screen**: no disabled talk button and no dot grid,
  but the waveform of the station that is playing (read from the stream, on
  317 of the 344 stations; HLS streams do not give access to the samples)
  and the level of the last seconds, with country, genre, bitrate, status,
  volume and sleep timer.
- **No talk button on HF, CB and POC**, which are listen only: the
  receiver's screen takes its place, wider, with a panel of readings
  (receiver, distance, signal in S units and dBm, mode and bandwidth, squelch
  or UTC, free minutes left).
- Header and display texts shrink to fit instead of ending in "...": the
  receiver is shown by its place, not by the long name its owner gave it.
- **Spectrum and waterfall** of the receiver on HF and CB, in place of the
  speaker grille, with the CB channel numbers on the scale and the signal's
  margin over the noise.
- **5 free minutes of live radio a day**, then Talky Pro or a short video
  for 24 hours. The one-time paywall after 10 minutes is gone.
- Onboarding: a page on live radio, in 14 languages.

#### Fixed
- **Black text on a black background in light mode.** Since 2.4 the default
  theme painted the screen almost black while the text stayed black; the
  walkie is yellow again in light mode, and the dark themes force dark mode.
- The theme background now reaches under the status bar: in light mode a
  white band sat above the yellow walkie.
- The selected band (LOCAL, HF, CB, POC) has a black outline: yellow on the
  yellow walkie it almost disappeared.
- The receiver is chosen near you from your time zone: from the Canary
  Islands the app picked one in France, 2,300 km away.

### [3.1.1] (105), never submitted, folded into 3.2

#### Fixed
- **The squelch no longer cuts AM and FM stations mid sentence.** After 4
  seconds of talking it took the station for a silent carrier and muted it
  for the rest of the transmission. It now tells voice from hiss by the audio,
  and opens again when someone talks over a carrier it had muted.
- **SCAN on CB stops on a noisy channel only on the first pass**, and moves on
  as soon as it hears that it is only noise, instead of waiting 7 seconds on
  every pass.

### [3.1] (103), on sale since November 2026

#### New
- **CB band** next to LOCAL, HF and POC: the real citizens band on 27 MHz,
  all 40 channels (AM on 1 to 35, LSB on 36 to 40 by default) and the DX area
  above channel 40, calling on 27.555 USB.
- CH up/down, 1 kHz fine tuning, AM/FM/LSB/USB, and a frequency you can type
  in the channel list.
- **SCAN on CB** (Talky Pro, or 24 hours with a short video): stops while
  someone transmits, moves on 3 s after.
- **Automatic squelch** (SQL): the hiss stays muted between transmissions.

#### Changed
- The "CB 27.555" entry left the HF list: it lives in the CB band now.

### [3.0] (113), 2026-10-16

#### New
- **HF** and **POC** bands: real shortwave from public KiwiSDR receivers and
  real public Mumble channels, listen only. SCAN and listening with the screen
  off are Talky Pro.

#### Removed
- The 19 fake frequencies, their recorded clips and the white noise switch.

### [2.48] (99), unreleased

- Explore no longer invents distances. The radar with 25/50/75/100 m rings and
  devices drawn at random positions is gone (MultipeerConnectivity gives no
  distance and no signal strength), and so are the "~20m" and "Strong/Weak"
  labels on each device. What is left is true: whether Talky is searching, and
  the list of devices found with their real status (available, request sent,
  connected). The empty-list hint now says what iPhone-to-iPhone really needs
  (Talky open, Wi-Fi and Bluetooth on) and that only Mac and Android need the
  same Wi-Fi network.
- No more em or en dashes in visible text, iOS and Mac, in every language.
- Mac: the copyright line in Settings and in the About box now carries the
  correct NIE and town.

#### Also in 2.48 (98)

- On iPhone 8, SE and other small screens, Explore and Connections now scroll:
  the "+" buttons to invite a device and "Restart discovery" no longer end up
  hidden under the bottom bar.
- The main walkie screen is more compact on small screens, and scrolls instead
  of pushing the header under the status bar when it still does not fit.
- The Pro screen shows the free trial only when the Apple ID can actually get
  it, only with the yearly plan selected, and the button says "Try free for N
  days". The yearly trial is now 7 days (set on App Store Connect).

### [2.46] · 2026-09-20

- The paywall trigger is consumed only once the paywall has actually appeared,
  so a trigger is no longer burned on a screen nobody saw.
- Prices and documentation aligned to what actually exists.
- Copyright line corrected: it carried an old VAT number dressed up as a NIE and
  the wrong town.

### [2.45] · 2026-08-19

- The rewarded ad gives something worth having; the radio states it is internet
  radio rather than FM.

### [2.44] · 2026-08-04

### [2.42] · 2026-08-03

### [2.41] · 2026-07-10

---

## Protocol

The TALKY1 wire protocol is specified in [`docs/TALKY1.md`](docs/TALKY1.md) and
is **shared by all three products**. It is versioned separately from the apps:
new message types and new fields are compatible and need no version change,
because every receiver ignores what it does not recognise. Anything that changes
the audio payload, the framing or the `HELLO` handshake is incompatible and needs
`TALKY2` published alongside `TALKY1`, for as long as shipped versions speak it.
