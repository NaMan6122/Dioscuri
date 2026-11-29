#!/usr/bin/env bash
#
# Stop and remove the Dioscuri/Snapcast LaunchAgents.
#   ./uninstall.sh          keep configs and logs
#   ./uninstall.sh --purge  also delete configs, caches, and logs
#
set -euo pipefail

PURGE=0
if [[ "${1:-}" == "--purge" ]]; then
    PURGE=1
fi

UID_NUM="$(id -u)"
LABELS=(
    "com.dioscuri.snapserver"
    "com.dioscuri.snapclient"
    "com.spotify-stereo.snapserver"
    "com.spotify-stereo.snapclient"
)

for label in "${LABELS[@]}"; do
    launchctl bootout "gui/$UID_NUM/$label" 2>/dev/null || true
    rm -f "$HOME/Library/LaunchAgents/$label.plist"
    echo "Removed $label"
done

pkill -f 'spotify-tap.py' 2>/dev/null || true
pkill -f 'pcmtap-helper' 2>/dev/null || true

if [[ "$PURGE" -eq 1 ]]; then
    rm -rf "$HOME/.config/dioscuri" \
           "$HOME/Library/Caches/dioscuri" \
           "$HOME/Library/Logs/dioscuri" \
           "$HOME/.config/spotify-stereo" \
           "$HOME/Library/Caches/spotify-stereo" \
           "$HOME/Library/Logs/spotify-stereo"
    echo "Removed configs, caches, and logs."
else
    echo "Kept configs and logs (run with --purge to delete them)."
fi

cat <<'EOF'

The Homebrew packages were not removed. To remove them too:
  brew uninstall snapcast uv

You can remove the System Audio Recording permission for pcmtap-helper in
System Settings -> Privacy & Security -> Screen & System Audio Recording.
EOF
