#!/bin/sh
# Gives the Flutter web entry files unique URLs per build, so no browser can
# keep running an old cached version after a deploy.
V=$(date +%Y%m%d%H%M%S)
cd "$(dirname "$0")/../build/web" || exit 1
cp main.dart.js "main.$V.dart.js"
cp flutter_bootstrap.js "flutter_bootstrap.$V.js"
sed -i "s#\"mainJsPath\":\"main.dart.js\"#\"mainJsPath\":\"main.$V.dart.js\"#" "flutter_bootstrap.$V.js"
sed -i "s#src=\"flutter_bootstrap.js\"#src=\"flutter_bootstrap.$V.js\"#" index.html
sed -i "s/__BV_BUILD__/$V/" index.html
echo "cache-busted build $V"
# start downloading the app code immediately, in parallel with the loader
sed -i "s#</head>#  <link rel=\"preload\" href=\"main.$V.dart.js\" as=\"script\">\n</head>#" index.html
# never register Flutter's (deprecated) service worker – it only delays start-up
sed -i 's#serviceWorkerSettings: {#serviceWorkerSettings: null \&\& {#' "flutter_bootstrap.$V.js"
