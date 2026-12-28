#!/bin/zsh
# Builds Scamp.app next to this script. "./build.sh install" moves it to ~/Applications.
set -e
cd "${0:A:h}"
mkdir -p Scamp.app/Contents/{MacOS,Resources}
cp Info.plist Scamp.app/Contents/Info.plist
cp Scamp.icns Scamp.app/Contents/Resources/
nice swiftc -O -target arm64-apple-macos14.2 Sources/*.swift -o Scamp.app/Contents/MacOS/Scamp
codesign --force --sign - Scamp.app
echo "Built $PWD/Scamp.app"
if [[ "$1" == install ]]; then
  mkdir -p ~/Applications
  # Moved aside rather than overwritten, so a copy that's running keeps its own files.
  [[ -e ~/Applications/Scamp.app ]] && mv ~/Applications/Scamp.app "$(mktemp -d)/Scamp-old.app"
  mv Scamp.app ~/Applications/Scamp.app      # moved, so Spotlight only finds one
  echo "Installed ~/Applications/Scamp.app"
fi
