#!/bin/sh
# Gives the scripts of the 3D library a new version, so browsers load them again after a release.
# Run it before `flutter build web` whenever a file in web/universe changed.
cd "$(dirname "$0")/../web/universe" || exit 1
V=$(date +%Y%m%d%H%M)
sed -i -E "s#(from '\./[a-z]+\.js\?v=)[0-9]+#\1$V#" library.js halls.js pc.js pcapps.js pcweb.js
sed -i -E "s#(src=\"\./library\.js)[^\"]*\"#\1?v=$V\"#" index.html
grep -hoE "[a-z]+\.js\?v=[0-9]+" library.js halls.js pc.js pcapps.js pcweb.js index.html | sort | uniq -c
