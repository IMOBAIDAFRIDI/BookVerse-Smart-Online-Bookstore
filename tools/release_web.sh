#!/bin/sh
# Cache-bust the finished web build, drop older entry files and deploy it.
cd "$(dirname "$0")/.." || exit 1
sh tools/cache_bust_web.sh || exit 1
cd build/web || exit 1
V=$(ls main.2*.dart.js | sort | tail -1 | sed 's/main\.\(.*\)\.dart\.js/\1/')
ls | grep -E '^(main|flutter_bootstrap)\.2' | grep -v "$V" | xargs -r rm -f
cd ../.. && sh tools/deploy_web.sh
