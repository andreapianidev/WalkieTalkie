# Talky: foreground service declarations for Google Play

Text for Play Console, App content, "Foreground service permissions". All types belong to one service,
`TalkyForegroundService`. The service declares a type only while that activity is really running, shows an
ongoing notification with a Stop action, and stops itself when nothing is left to keep alive.

Declared on 22 December 2026 with these uses and videos (site repository, `sito-web/talky/google-play/`):

- connectedDevice, continuous data transfer: https://www.andreapiani.com/talky/google-play/connected-device.mp4
- mediaPlayback, media playback: https://www.andreapiani.com/talky/google-play/media-playback.mp4
- microphone, background audio input: https://www.andreapiani.com/talky/google-play/microphone.mp4

Test setup for the videos: two Android 10+ phones with Talky on the same Wi-Fi network, microphone, nearby
devices and notification permissions granted.

## connectedDevice (`FOREGROUND_SERVICE_CONNECTED_DEVICE`)

**What it does for the user.** Talky is a walkie-talkie between phones on the same local network, without
servers or accounts. While the walkie is on, the service keeps the TCP connections with the nearby devices
open and stays discoverable on the local network, so a voice message from another phone is heard even with
the screen off or another app in front.

**Why it cannot wait.** Voice is live. If the connection is suspended or the work is deferred, the message is
lost: the sender is talking now and nothing is stored on a server.

**Steps.**
1. Open Talky on phone A and phone B (WALKIE-TALKIE tab) and wait until each lists the other under "Devices".
2. On phone B press Home and lock the screen.
3. Open the notification shade on phone B: the Talky notification shows the channel and the connected devices.
4. On phone A hold the PTT button and speak. Phone B plays the voice and, if Talky is not on screen, shows
   "Incoming Transmission".
5. Tap **Stop** in the notification on phone B: the notification disappears and the service ends.

## mediaPlayback (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`)

**What it does for the user.** Plays internet radio stations (and live listening audio) while Talky is in the
background, with Stop, Next station and Mute in the notification. Playback can also be started from the home
screen widgets and from the "Radio" Quick Settings tile.

**Why it cannot wait.** It is audio the user has just asked to hear; interrupting or delaying it breaks the
feature.

**Steps.**
1. Open Talky, WORLD RADIO tab, tap a station.
2. Press Home and lock the screen: the station keeps playing.
3. Open the notification shade: station name and frequency, **Stop**, **Next station**, **Mute**.
4. Tap **Next station**, then **Stop**.
5. From the home screen add the "My radios" widget and tap its play button: the station starts without
   opening the app. The "Radio" Quick Settings tile does the same.

## microphone (`FOREGROUND_SERVICE_MICROPHONE`)

**What it does for the user.** Sends the user's voice to the other phones while they are talking on the
walkie. The type is added only when transmission starts from the visible app, with the microphone permission
granted, and removed when it ends. The microphone is never started from the background, at boot, from a
widget or from the tile.

**Why it cannot wait.** Push to talk captures speech in real time; audio not captured while the button is
held is lost.

**Steps.**
1. With both phones connected as above, open Talky on phone A.
2. Hold the central PTT button and speak: the screen shows TX, Android shows the microphone indicator, and
   the Talky notification reads "Walkie-talkie transmission in progress".
3. While still holding, pull down the notification shade to show it.
4. Release: the microphone indicator disappears and the notification returns to the listening state.
