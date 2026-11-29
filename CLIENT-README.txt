Dioscuri - next Mac quick start
================================

1. Install Homebrew if it is not already installed: https://brew.sh

2. Open Terminal in this folder and run:

       chmod +x setup.sh build-snapclient.sh status.sh uninstall.sh
       ./setup.sh client HyveMind.local

   Replace HyveMind.local with the server Mac's Bonjour name if different.
   Find it on the server Mac with:  scutil --get LocalHostName

3. Set System Settings -> Sound -> Output to "MacBook Pro Speakers".

4. On the SERVER Mac, open Spotify and choose "This Mac" / "This Computer"
   in the device picker, then press play. All Macs should now play in sync.

Web control panel:
   http://HyveMind.local:1780

Logs:
   ~/Library/Logs/dioscuri/

The first run compiles a patched Snapclient; it can take a minute or two.
See README.md for tuning and troubleshooting.
