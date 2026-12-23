#!/usr/bin/env bash
# Creates the web (PWA) files for both apps and installs packages. Run once: bash setup.sh
set -e
for app in mess_app admin_panel; do
  tmp=$(mktemp -d)
  (cd "$tmp" && flutter create --platforms=web --project-name "$app" "$app" > /dev/null)
  rm -rf "apps/$app/web"
  cp -R "$tmp/$app/web" "apps/$app/web"
  rm -rf "$tmp"
  (cd "apps/$app" && flutter pub get)
done
echo "Done. Next: README step 5 (run the apps)."
