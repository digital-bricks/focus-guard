#!/bin/zsh
# Builds Focus Guard and starts it at every login (a LaunchAgent). Run again after pulling changes.
# Remove: ./install-login.sh --remove
set -e
cd ${0:A:h}
LABEL=com.github.digital-bricks.focus-guard
PLIST=~/Library/LaunchAgents/$LABEL.plist
launchctl bootout gui/$(id -u)/$LABEL 2>/dev/null || true
if [[ $1 == --remove ]]; then rm -f $PLIST; echo "removed"; exit 0; fi
./build.sh
BIN="$PWD/Focus Guard.app/Contents/MacOS/FocusGuard"
mkdir -p ~/Library/LaunchAgents
cat > $PLIST <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BIN</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
P
launchctl bootstrap gui/$(id -u) $PLIST
echo "Focus Guard starts at login. Allow it in System Settings → Privacy & Security → Accessibility when asked."
