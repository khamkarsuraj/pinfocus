#!/bin/bash
# Renders the website's 22 screens through PinfocusTests/SiteScreenshotTests and converts them to WebP in
# site/assets/screens/. The test host is the sandboxed app, so the PNG masters are written to its container
# and stay there; only the WebP files go into the site. Needs cwebp (brew install webp).
#
# Each WebP should stay under 450 KB (the hero may reach 600 KB). The gradients band at low quality, so
# the quality is 86 with sharp YUV; raise a file's quality to 90 if it shows banding, or add
# `-near_lossless 60` if one still comes out too large.
set -euo pipefail
cd "$(dirname "$0")/.."
container="$HOME/Library/Containers/app.pinfocus.mac/Data/tmp/site-screenshots"
output="site/assets/screens"
quality="${WEBP_QUALITY:-86}"

if [ "${SKIP_RENDER:-}" != 1 ]; then
  rm -rf "$container"
  TEST_RUNNER_PINFOCUS_SITE_SCREENSHOT_DIR=site-screenshots xcodebuild \
    -project Pinfocus.xcodeproj -scheme Pinfocus -destination 'platform=macOS' \
    ${DERIVED_DATA:+-derivedDataPath "$DERIVED_DATA"} \
    -only-testing:PinfocusTests/SiteScreenshotTests test \
    | grep -E "Site screenshots:|error:|\*\* TEST"
fi

mkdir -p "$output"
for png in "$container"/*.png; do
  name="$(basename "${png%.png}")"
  cwebp -quiet -q "$quality" -m 6 -sharp_yuv "$png" -o "$output/$name.webp"
done
ls -la "$output"
