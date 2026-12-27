#!/bin/sh
# Puts the temperature into Pi-hole's side bar, above "Active". Runs while the image is built.
# Stops the build when Pi-hole changed the page, so that an official update never removes the temperature unnoticed.
set -eu
web=${1:-/var/www/html/admin}
page=$web/scripts/lua/sidebar.lp
place='<span id="status"></span><br>'
fail() { echo "TEMPERATURE: $1. See 'Temperature' in README.md" >&2; exit 1; }

[ "$(grep -cF "$place" "$page")" = 1 ] || fail "the place for it is no longer in $page"
grep -q 'id="temperature"' "$page" && fail "Pi-hole's page now has its own temperature; ours may go"
[ -s "$web/scripts/js/temperature.js" ] || fail "temperature.js is missing"
grep -q '<?=webhome?>' "$page" || fail "the page no longer knows webhome"

version=$(md5sum "$web/scripts/js/temperature.js" | cut -c1-8)
sed -i "s|$place|<span id=\"temperature\"></span><br>\n                    &|" "$page"
printf '<script defer src="<?=webhome?>scripts/js/temperature.js?v=%s"></script>\n' "$version" >> "$page"
[ "$(grep -c 'id="temperature"' "$page")" = 1 ] || fail "it could not be added"
echo "TEMPERATURE: added"
