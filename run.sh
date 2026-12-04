#!/bin/sh
# Launch the Connect IQ simulator (if needed) and load the watchface.
SDK="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.2.0-2026-06-09-92a1605b2"
export JAVA_HOME=/opt/homebrew/opt/openjdk@17
export PATH="$JAVA_HOME/bin:$SDK/bin:$PATH"
cd "$(dirname "$0")"
pgrep -f "ConnectIQ.app" > /dev/null || { open "$SDK/bin/ConnectIQ.app"; sleep 8; }
exec monkeydo bin/instinct3solar.prg instinct3solar45mm
