<div align="center">

<img src="assets/header.svg" alt="Dioscuri — all your Macs, one queue, perfectly in sync" width="100%" />

<br />

[![Platform](https://img.shields.io/badge/platform-macOS%2014.2%2B-black?logo=apple&logoColor=white)](#requirements)
[![Spotify](https://img.shields.io/badge/Spotify-Free%20%2F%20Premium-1DB954?logo=spotify&logoColor=white)](#why-this-exists)
[![License](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE)
[![PRs](https://img.shields.io/badge/PRs-welcome-brightgreen)](#contributing)

[Quick start](#-quick-start) · [How it works](#-how-it-works) · [Tuning](#-tuning) · [Troubleshooting](#-troubleshooting) · [Contributors](#-contributors)

</div>

---

## ✨ What is this?

Dioscuri turns two or more Macs into one synchronized Spotify speaker
system. Put two in the same room, put one in each room, or scale it across the
house — they all play the same track with a shared clock.

> **Dioscuri** is named after Castor and Pollux, the inseparable twins of Greek
> myth. Two speakers, one song.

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

Every Mac receives the **same full stereo mix** with sample-level sync. This is
a grouped-zone setup, not a left/right channel split (see [True L/R](#true-lr)).

## 🚨 Why this exists

Spotify used to work with open-source Connect receivers such as `librespot`
and `go-librespot`. In 2026 Spotify began refusing audio decryption keys to
those clients for many accounts:

```
failed retrieving aes key with code 1
```

That error is **Spotify-side**, not a configuration problem. It affects new
accounts, some Premium accounts, and accounts that used to work. No librespot
version can fix it.

Instead of impersonating a Spotify Connect device, Dioscuri lets the
**official Spotify desktop app** play normally and taps only Spotify's audio
using macOS's built-in Core Audio process-tap API. That works with **Free and
Premium** accounts, needs no virtual audio driver, and keeps notification
sounds out of the stream.

> Roon cannot play Spotify (it supports Tidal, Qobuz, and local files). This
> project gives you a Roon-like Spotify zone without Roon.

## 🧭 Prior art

The building blocks are not new, and this project happily stands on them:

- [Snapcast](https://github.com/snapcast/snapcast) — the synchronized multiroom engine
- [pcmtap](https://github.com/sbetko/pcmtap) — Core Audio process-tap capture
- [floydnant/snapcast-source](https://github.com/floydnant/snapcast-source) — a macOS system-audio → Snapcast menu bar app with a relay
- [tsirysndr/snapcaster](https://github.com/tsirysndr/snapcaster) — a Core Audio HAL virtual device → Snapcast/Squeezebox streamer
- [Consort](https://consortaudio.com/) — commercial per-app audio routing on macOS

What this repo adds is the **packaging and the Spotify-specific path**: capture only
Spotify (not all system audio), use the official desktop app so it survives
Spotify's 2026 DRM change, install everything with one command, ship a patched
macOS Snapclient, and make adding a second/third/fourth Mac a one-liner. It is a
small, opinionated utility — not a new protocol or a new sync engine.

## 🎯 Features

- 🔊 **Sample-synced multiroom audio** via [Snapcast](https://github.com/snapcast/snapcast)
- 🎵 **Works with Spotify Free and Premium** — the official desktop app does the playback
- 🚫 **No BlackHole / Soundflower / kernel audio driver**
- 🎧 **Spotify-only capture** — Slack pings and YouTube audio stay on the server Mac
- ⚡ **Low latency** — 400 ms default end-to-end buffer, PCM over LAN
- 🖥️ **Snapweb control panel** for volumes, mute, and per-client latency
- 🔁 **LaunchAgents** keep the server and client running after login/reboot
- 🛠️ **Patched Snapclient** included for the macOS 26/27 CoreAudio crash
- 📦 **One-command client bundle** for each additional Mac

## 🚀 Quick start

### Requirements

- Two or more Macs on the same Wi-Fi/LAN (5 GHz Wi-Fi or Ethernet is best)
- macOS 14.2 or later on the server Mac (Core Audio process taps)
- The official Spotify desktop app on the server Mac
- [Homebrew](https://brew.sh) on every Mac
- Xcode Command Line Tools on every Mac
- **System Audio Recording** permission for `pcmtap-helper` on the server Mac
- The server Mac must stay awake while listening

Spotify Premium is **not** required.

### 1. Clone

On the server Mac:

```bash
git clone https://github.com/NaMan6122/Dioscuri.git
cd dioscuri
```

### 2. Set up the server Mac

```bash
./setup.sh server
```

This installs `snapcast` and `uv`, creates a small Python capture environment,
downloads the Snapweb control panel, builds a patched `snapclient`, writes the
config, and starts the LaunchAgents.

macOS will ask for **System Audio Recording** permission. Allow
`pcmtap-helper` here:

```
System Settings → Privacy & Security → Screen & System Audio Recording
```

### 3. Set up the next Mac

Copy `dist/dioscuri-client.zip` to the next Mac (AirDrop works), or
clone this repo there, then:

```bash
unzip dioscuri-client.zip
cd dioscuri-client
chmod +x setup.sh build-snapclient.sh status.sh uninstall.sh
./setup.sh client HyveMind.local
```

Replace `HyveMind.local` with the server Mac's Bonjour name. Find it on the
server with:

```bash
scutil --get LocalHostName   # e.g. HyveMind
```

The client also builds the patched `snapclient` locally (1–2 minutes).

### 4. Play

1. On every Mac, set **System Settings → Sound → Output** to **MacBook Pro Speakers**.
2. On the **server Mac**, open Spotify and press play.
3. In Spotify's device picker, choose **This Mac** / **This Computer**.
4. All Macs should now play in sync.

> Do **not** choose a phone, TV, or another Connect device. The tap only hears
> audio that the Spotify app is actually playing on the server Mac.

The tap mutes Spotify's direct output while it runs, so you won't hear a
doubled copy. Sound comes from Snapcast on every Mac.

### 5. Add more Macs (optional)

Yes, this scales beyond two. Repeat step 3 on every additional Mac with the
same server name:

```bash
./setup.sh client HyveMind.local
```

All clients join the same stream and stay in sync. For 4–5 Macs, wired Ethernet
or a strong 5 GHz Wi-Fi network is recommended. At PCM 48 kHz / 16-bit / stereo,
each Mac uses about **1.5 Mbps**, so five Macs is roughly **7.5 Mbps** total.
The server handles that easily.

You can adjust each Mac's volume and latency independently in the web panel.
If you later want separate zones (e.g. kitchen vs. living room), that needs
multiple streams or servers; the current setup is one big group.

### Handy make targets

```bash
make server              # set up this Mac as the server
make client              # set up this Mac as a client
make client SERVER=...   # client pointing at a specific server
make bundle              # rebuild dist/dioscuri-client.zip
make status              # health check
make uninstall           # stop and remove the LaunchAgents
```

## 🎛️ Control panel

Open:

```
http://HyveMind.local:1780
```

From there you can:

- set each Mac's volume independently
- mute a Mac
- nudge per-client latency if one speaker sounds early
- see whether the stream is `playing` or `idle`

Use the web panel (or the Mac's volume keys) for volume. Spotify's own volume
slider may not affect the tapped signal because the tap reads it at full level.

## ⚙️ How it works

```mermaid
flowchart LR
    A["Spotify desktop app<br/>(server Mac, This Mac)"] -->|Core Audio process tap| B["spotify-tap.py<br/>48 kHz · 16-bit · stereo"]
    B -->|PCM stdout| C["Snapserver<br/>:1704"]
    C -->|TCP| D["Snapclient<br/>(server Mac)"]
    C -->|TCP| E["Snapclient<br/>(additional Macs)"]
    D --> F["MacBook Pro speakers"]
    E --> G["MacBook Pro speakers"]

    style A fill:#1DB954,color:#000,stroke:#12833b
    style C fill:#222,color:#fff,stroke:#555
    style D fill:#333,color:#fff,stroke:#555
    style E fill:#333,color:#fff,stroke:#555
```

1. **Spotify** plays normally on the server Mac using its licensed DRM path.
2. **`pcmtap`** creates a Core Audio process tap for Spotify and mutes Spotify's direct speaker output.
3. **`spotify-tap.py`** converts the tap's float32 frames to 48 kHz, 16-bit stereo PCM and writes them to stdout.
4. **Snapserver** reads that PCM stream and distributes it over TCP.
5. **Snapclient** on each Mac plays the stream against a shared server clock.

The patch in `patches/snapclient-coreaudio-fix.patch` fixes an uninitialized
`lastChunkTick` in Snapcast's macOS CoreAudio player that crashes `snapclient`
on macOS 26/27 as soon as audio starts.

## 🔧 Tuning

The main knob is `buffer` in `~/.config/dioscuri/snapserver.conf`:

```ini
[stream]
buffer = 400
```

| Symptom | Change |
| --- | --- |
| Dropouts / stutters | Raise `buffer` to `600` or `800` |
| Too much delay after pressing play | Lower `buffer` to `250` (needs stable Wi-Fi) |
| Crackles | Use 5 GHz/Ethernet, raise the buffer, or switch `codec = pcm` to `codec = flac` |

Restart the server after editing:

```bash
launchctl kickstart -k "gui/$(id -u)/com.dioscuri.snapserver"
```

For phase alignment, use the per-client **latency** field in the web panel. Add
a few milliseconds to the client that sounds early.

## 🩺 Troubleshooting

Run the health check first:

```bash
./status.sh
```

<details>
<summary><b>Stream says “idle” and there is no sound</b></summary>

- Make sure Spotify is playing on the **server Mac**.
- In Spotify's device picker, choose **This Mac** / **This Computer**.
- Confirm the tap is running:

  ```bash
  pgrep -fl 'spotify-tap|pcmtap-helper'
  ```

- Check the server log for the tap:

  ```bash
  tail -f ~/Library/Logs/dioscuri/snapserver.log
  ```

  You should see:

  ```
  spotify-tap: capturing Spotify via Core Audio tap: 48000 Hz, 2 ch
  ```

</details>

<details>
<summary><b>Stream says “playing” but one Mac is silent</b></summary>

- Set that Mac's output to **MacBook Pro Speakers**.
- Check its Snapcast volume in `http://HyveMind.local:1780`.
- Check the client log:

  ```bash
  tail -f ~/Library/Logs/dioscuri/snapclient.log
  ```

</details>

<details>
<summary><b>“pcmtap-helper” is not allowed</b></summary>

Open **System Settings → Privacy & Security → Screen & System Audio Recording**
and enable `pcmtap-helper` (it may appear under “System Audio Recording Only”).
Then restart the server:

```bash
launchctl kickstart -k "gui/$(id -u)/com.dioscuri.snapserver"
```

</details>

<details>
<summary><b>Spotify is silent on the server Mac</b></summary>

That is expected while the tap is active: the tap mutes Spotify's direct
output so it isn't heard twice. Sound comes out through Snapcast. If you stop
Snapcast, the tap closes and Spotify should unmute; if it doesn't, pause/play
once or restart Spotify.

</details>

<details>
<summary><b>The patched Snapclient build fails</b></summary>

Install the Xcode Command Line Tools, then rerun:

```bash
xcode-select --install
./build-snapclient.sh
```

The build is pinned to Snapcast 0.35.0 in `build-snapclient.sh`. If Homebrew
moves to a newer version, the patch may need refreshing.

</details>

<details>
<summary><b>The Macs fall asleep</b></summary>

Snapcast cannot wake a sleeping Mac. Keep the server Mac awake while listening:

```bash
caffeinate -dimsu
```

Closing a MacBook lid still sleeps it unless it is connected to power and an
external display.

</details>

## ❓ FAQ

<details>
<summary><b>Do I need Spotify Premium?</b></summary>

No. The official Spotify app does the playback, so Free accounts work. Ads are
captured along with the music.

</details>

<details>
<summary><b>Why not just use Spotify Connect?</b></summary>

Spotify Connect allows one active device at a time, and Group Sessions are not
sample-synced. Also, since the 2026 DRM change, many accounts cannot use
open-source Connect receivers at all. The tap avoids both problems.

</details>

<details>
<summary><b>Does this send my notifications to the other Mac?</b></summary>

No. The tap is scoped to Spotify's bundle ID (`com.spotify.client`), so only
Spotify audio is captured.

</details>

<details>
<summary><b>Can I use AirPods or Bluetooth speakers?</b></summary>

You can, but Bluetooth adds its own latency. For a tight stereo pair, use the
built-in MacBook speakers or wired output.

</details>

<details>
<summary><b>Can I play Spotify on my phone and send it to the Macs?</b></summary>

Not with this method. The capture is local to the server Mac, so Spotify must
be playing on that Mac (“This Mac”).

</details>

<details>
<summary><b>Can I add four or five Macs?</b></summary>

Yes. Run `./setup.sh client HyveMind.local` on each additional Mac. They all
join the same stream and share the same clock. For 4–5 Macs, prefer wired
Ethernet or strong 5 GHz Wi-Fi; the bandwidth is only about 1.5 Mbps per Mac.
Use the web panel to set each Mac's volume and latency.

</details>

## <a name="true-lr"></a>🎚️ True L/R

This setup sends the **full stereo mix** to every Mac. Each MacBook already has
stereo speakers, so this is usually the best “bigger sound” result.

A true left/right pair (Mac A = left channel only, Mac B = right channel only)
is possible, but Snapcast's macOS client has no per-client channel mapping. It
would need extra audio routing on each Mac and is significantly more fragile.
Ask if you want to explore it later; don't start there.

## 🗂️ Repo layout

```text
.
├── setup.sh                  # server/client installer
├── spotify-tap.py            # Core Audio tap → PCM stream
├── build-snapclient.sh       # builds the patched macOS client
├── Makefile                  # server/client/bundle shortcuts
├── assets/
│   ├── header.svg            # README product header
│   └── header.png            # social/export version
├── patches/
│   └── snapclient-coreaudio-fix.patch
├── status.sh                 # health check
├── uninstall.sh              # stop and remove LaunchAgents
├── dist/
│   └── dioscuri-client.zip
├── CLIENT-README.txt         # quick start for extra Macs
├── SOCIAL.md                 # launch copy for X/Twitter
├── CONTRIBUTORS.md
├── LICENSE
└── README.md
```

## 📣 Share

Launch copy, alt text, and media suggestions live in [SOCIAL.md](SOCIAL.md).

## 🤝 Contributing

PRs are welcome. Good places to help:

- test on Intel Macs and older macOS versions
- improve the tap reconnection/error handling
- add a true L/R channel-routing path
- improve Linux/Windows support for the Snapcast side
- report Spotify desktop-app changes

If you use an AI pair, credit it in the commit trailer:

```text
Co-authored-by: Name <email@example.com>
```

## 👥 Contributors

- [@NaMan6122](https://github.com/NaMan6122) — author and maintainer
- [@Anvaya-Cli](https://github.com/Anvaya-Cli) — contributor and co-author

## 📄 License

GPL-3.0-or-later. See [LICENSE](LICENSE).

This project includes a patch against
[Snapcast](https://github.com/snapcast/snapcast), which is GPL-3.0-or-later.

## 🙏 Acknowledgements

- [Snapcast](https://github.com/snapcast/snapcast) — synchronized multiroom audio
- [Snapweb](https://github.com/snapcast/snapweb) — web control panel
- [pcmtap](https://github.com/sbetko/pcmtap) — Core Audio process-tap capture
- [Homebrew](https://brew.sh) — package management

---

<div align="center">

Made for MacBook speakers, late-night playlists, and rooms that deserve more sound.

</div>
