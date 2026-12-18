#!/bin/sh
# Deploys the built web app to whichever Firebase Hosting site currently serves
# the store. After an administrator moves the store to a new .web.app address
# (Admin → Website address) the old site only holds the 301 redirect, so new
# builds must go to the new site – this script reads it from the live config.
set -e
cd "$(dirname "$0")/.."
PROJECT=bookverse-1214-13658
KEY=AIzaSyCEvsIlARwuEfsRrD6ROn2wPg5eF2zavYs
SITE=$(curl -s "https://firestore.googleapis.com/v1/projects/$PROJECT/databases/(default)/documents/siteConfig/live?mask.fieldPaths=domain&key=$KEY" \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('fields',{}).get('domain',{}).get('mapValue',{}).get('fields',{}).get('site',{}).get('stringValue',''))" 2>/dev/null || true)
SITE=${SITE:-$PROJECT}
echo "Deploying web build to Hosting site: $SITE"
python3 - "$SITE" <<'EOF'
import json, sys
site = sys.argv[1]
cfg = json.load(open('firebase.json'))
cfg['hosting']['site'] = site
json.dump(cfg, open('.firebase.deploy.json', 'w'), indent=2)
EOF
firebase deploy --only hosting --project "$PROJECT" --config .firebase.deploy.json
rm -f .firebase.deploy.json
