#!/bin/sh
# Checks the proxy sheet (Redesign/Proxies/ProxyPDF.swift, ProxyPictures.swift): the layout on A4 and Letter,
# the JPEG frame reader and a live sheet from the card feed read back with PDFKit. Given a folder, it also
# writes both sheets there, to print one and measure a card (63 x 88 mm). Run after touching those files:
#   sh tools/check-proxies/run.sh [folder]
set -e
here="$(cd "$(dirname "$0")" && pwd)"
app="$here/../../Riftbound Companiokay"
tmp=$(mktemp -d)
xcrun swiftc -O -o "$tmp/check" "$here/main.swift" \
  "$app/Redesign/Proxies/ProxyPDF.swift" "$app/Redesign/Proxies/ProxyPictures.swift"
"$tmp/check" "$@"
rm -rf "$tmp"
