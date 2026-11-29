# Spotify Stereo: two MacBooks, one synced Spotify zone

This turns two MacBook Pros into one synchronized Spotify speaker pair, Roon-style.

```
 Spotify desktop app (server Mac, playing on "This Mac")
          │  Core Audio process tap (Spotify muted locally)
          ▼
    spotify-tap.py ──raw PCM──▶ snapserver
                                  │
                                  │ TCP 1704
                     ┌────────────┴────────────┐
                     ▼                         ▼
               snapclient                  snapclient
               (Mac A)                     (Mac B)
            MacBook speakers            MacBook speakers
```

Both Macs receive the **same full stereo mix** with a shared clock, so they play in
sample-level sync. This is the classic whole-home/grouped-zone approach, not a
left/right channel split (see [True L/R](#true-lr) below).

## Why this setup?

Spotify used to work through open-source Connect receivers such as
`librespot` and `go-librespot`. In 2026 Spotify began refusing audio
decryption keys to those clients for many accounts. The symptom is:

```
failed retrieving aes key with code 1
```

That error is Spotify-side, not a configuration problem. It affects new
accounts, some Premium accounts, and even accounts that used to work.

Instead of impersonating a Spotify Connect device, this setup lets the
**official Spotify desktop app** play normally and taps only Spotify's audio
using macOS's built-in Core Audio process-tap API. That works with Free and
Premium accounts, needs no virtual audio driver, and does not send
notification sounds to the other Mac.

Roon itself cannot play Spotify (it supports Tidal, Qobuz, and local files), so
this is a separate Spotify-only zone that behaves like a Roon group.

## What you need

- Two Macs on the same Wi-Fi/LAN (5 GHz Wi-Fi or Ethernet is best).
- macOS 14.2 or later on the server Mac (for Core Audio process taps).
- The official Spotify desktop app on the server Mac.
- [Homebrew](https://brew.sh) on both.
- Xcode Command Line Tools on both (the setup installs the build tools it needs).
- System Audio Recording permission for `pcmtap-helper` on the server Mac.
- The server Mac must stay awake while listening.

Spotify Premium is **not** required for this capture method.

## Install

### Mac A: the server (the Mac that plays Spotify)

```bash
cd ~/Documents/Projects/spotify-stereo
./setup.sh server
```

This installs `snapcast` and `uv`, creates a small Python capture environment,
downloads the Snapweb control panel, writes the Snapcast config, and starts
LaunchAgents so everything comes back after login/reboot.

It also compiles a patched `snapclient` into
`~/.config/spotify-stereo/bin/` on first run. Homebrew's 0.35.0 binary crashes
on macOS 26/27 as soon as audio starts; the patch fixes that. The build takes a
minute or two and needs the Xcode Command Line Tools if they aren't installed
already.

During setup macOS will ask for **System Audio Recording** permission. Allow
`pcmtap-helper` under:

```
System Settings → Privacy & Security → Screen & System Audio Recording
```

The server Mac is also a speaker, so it runs `snapclient` too.

### Mac B: the second speaker

Copy this folder to the second Mac (AirDrop is fine), then:

```bash
cd spotify-stereo
./setup.sh client HyveMind.local
```

This Mac builds the same patched `snapclient` locally the first time.

A ready-to-send copy of the client files is in
`dist/spotify-stereo-client.zip`; AirDrop that to the second Mac if you don't
want to copy the whole project folder (the `.build/` directory is not needed).

Replace `HyveMind.local` with the server Mac's Bonjour name if it is different.
You can find it on the server with:

```bash
scutil --get LocalHostName   # e.g. HyveMind
```

### First playback

1. On both Macs, set **System Settings → Sound → Output** to **MacBook Pro Speakers**.
2. On the **server Mac**, open Spotify and press play.
3. In Spotify's device picker, choose **This Mac** / **This Computer**.
4. Both Macs should now play the same song in sync.

Do **not** choose a phone, TV, or another Connect device. The tap only hears
audio that the Spotify app is actually playing on the server Mac.

The tap mutes Spotify's own speaker output while it is running, so you will not
hear a doubled/delayed copy. Sound comes from Snapcast on both Macs.

Open the Snapcast web control panel at:

```
http://HyveMind.local:1780
```

It shows each Mac as a client, lets you set volumes, and has per-client latency
controls if you ever need to nudge one speaker.

## Everyday use

- Play Spotify on the server Mac and select **This Mac**.
- Both Macs follow automatically.
- Use the Snapcast web panel to mute one Mac, change volumes, or check sync.
- Use the web panel (or the Mac's volume keys) for volume. Spotify's own volume
  slider may not affect the tapped signal because the tap reads it at full level.

## Tuning

The main knob is `buffer` in `~/.config/spotify-stereo/snapserver.conf`:

```ini
[stream]
buffer = 400
```

- **Dropouts / stutters:** raise to `600` or `800`.
- **Too much delay after pressing play:** lower to `250` (requires stable Wi-Fi).
- **Crackles:** use 5 GHz/Ethernet, raise the buffer, or change `codec = pcm` to
  `codec = flac` (FLAC adds ~26 ms but uses less bandwidth).

Restart the server after editing:

```bash
launchctl kickstart -k "gui/$(id -u)/com.spotify-stereo.snapserver"
```

If the two Macs are slightly out of phase, use the per-client **latency** field
in the web panel. Add a few milliseconds to the client that sounds early.

## Troubleshooting

Run the health check first:

```bash
./status.sh
```

### No sound, but the stream says "idle"

- Make sure Spotify is playing on the **server Mac**, not on your phone or a
  Connect device. Choose **This Mac** in the device picker.
- Check that the tap is running:

  ```bash
  pgrep -fl 'spotify-tap|pcmtap-helper'
  ```

- Check the server log:

  ```bash
  tail -f ~/Library/Logs/spotify-stereo/snapserver.log
  ```

  You should see `capturing Spotify via Core Audio tap: 48000 Hz, 2 ch`.

### No sound, but the stream says "playing"

- Set both Macs' output to **MacBook Pro Speakers**.
- Check the Snapcast volumes in `http://HyveMind.local:1780`.
- Check `~/Library/Logs/spotify-stereo/snapclient.log`.

### “pcmtap-helper” is not allowed

Open **System Settings → Privacy & Security → Screen & System Audio Recording**
and enable `pcmtap-helper` (the permission may appear under “System Audio
Recording Only”). Then restart the server:

```bash
launchctl kickstart -k "gui/$(id -u)/com.spotify-stereo.snapserver"
```

### Spotify is silent on the server Mac

That is expected while the tap is active: the tap mutes Spotify's direct
output so it isn't heard twice. Sound comes out through Snapcast. If you stop
Snapcast, the tap closes and Spotify should unmute; if it doesn't, pause/play
once or restart Spotify.

### The patched Snapclient build fails

Install the Xcode Command Line Tools, then rerun:

```bash
xcode-select --install
./build-snapclient.sh
```

The build is pinned to Snapcast 0.35.0 in `build-snapclient.sh`. If Homebrew
moves to a newer version, the patch may need refreshing.

### Macs fall asleep

Snapcast cannot wake a sleeping Mac. Keep the server Mac awake while listening:

```bash
caffeinate -dimsu
```

Closing a MacBook lid still sleeps it unless it is connected to power and an
external display.

## True L/R

This setup sends the **full stereo mix** to both Macs. Each MacBook already has
stereo speakers, so this is usually the best "bigger sound" result.

A true left/right pair (Mac A = left channel only, Mac B = right channel only)
is possible, but Snapcast's macOS client has no per-client channel mapping. It
would need extra audio routing on each Mac and is significantly more fragile.
Ask if you want to explore that later; don't start there.

## Uninstall

```bash
./uninstall.sh          # stops and removes the LaunchAgents, keeps configs/logs
./uninstall.sh --purge  # also removes configs, caches, logs, and the capture venv
```

To remove the Homebrew packages too:

```bash
brew uninstall snapcast uv
```

The System Audio Recording permission for `pcmtap-helper` can be removed in
System Settings if you no longer want it.

## Files it creates

| Path | Purpose |
| --- | --- |
| `~/.config/spotify-stereo/snapserver.conf` | Snapcast server config |
| `~/.config/spotify-stereo/spotify-tap.py` | Core Audio tap → PCM stream |
| `~/.config/spotify-stereo/venv/` | Python environment for the tap |
| `~/.config/spotify-stereo/bin/snapclient` | Patched Snapclient binary |
| `~/Library/LaunchAgents/com.spotify-stereo.snapserver.plist` | Starts the server at login |
| `~/Library/LaunchAgents/com.spotify-stereo.snapclient.plist` | Starts the client at login |
| `~/Library/Logs/spotify-stereo/` | Logs |
