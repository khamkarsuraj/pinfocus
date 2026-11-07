#!/bin/bash
# Renders the five App Store screenshots (#34) through PinfocusTests/AppStoreScreenshotTests and copies
# them to AppStore/screenshots/. The test host is the sandboxed app, so the files are written to its
# container first.
set -euo pipefail
cd "$(dirname "$0")/.."
container="$HOME/Library/Containers/app.pinfocus.mac/Data/tmp/appstore-screenshots"
rm -rf "$container"
TEST_RUNNER_PINFOCUS_SCREENSHOT_DIR=appstore-screenshots xcodebuild \
  -project Pinfocus.xcodeproj -scheme Pinfocus -destination 'platform=macOS' \
  -only-testing:PinfocusTests/AppStoreScreenshotTests test \
  | grep -E "Screenshots:|error:|\*\* TEST"
mkdir -p AppStore/screenshots
cp "$container"/*.png AppStore/screenshots/
ls -la AppStore/screenshots
