#!/bin/sh
# Builds ClaudeUsage.app and installs it to /Applications.
set -e
cd "$(dirname "$0")"
A=ClaudeUsage.app
rm -rf $A && mkdir -p $A/Contents/MacOS
swiftc -O main.swift Costs.swift -o $A/Contents/MacOS/ClaudeUsage
cat > $A/Contents/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ClaudeUsage</string>
<key>CFBundleIdentifier</key><string>local.claudeusage</string>
<key>CFBundleName</key><string>ClaudeUsage</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign -s - --force $A
pkill -x ClaudeUsage || true
rm -rf /Applications/$A && cp -R $A /Applications/
open /Applications/$A
