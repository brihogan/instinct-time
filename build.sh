#!/bin/sh
# Build the Instinct Time watchface for the Garmin Instinct 3 Solar (45mm/50mm).
SDK="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.2.0-2026-06-09-92a1605b2"
export JAVA_HOME=/opt/homebrew/opt/openjdk@17
export PATH="$JAVA_HOME/bin:$SDK/bin:$PATH"
cd "$(dirname "$0")"
exec monkeyc -f monkey.jungle -d instinct3solar45mm -o bin/instinct3solar.prg -y developer_key.der "$@"
