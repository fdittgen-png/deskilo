# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Read by the checks of the site (source), not run by itself.

# Prints the address of every script and stylesheet the entry page in the file $1 names, one a line.
entry_scripts() {
  tr '\n' ' ' < "$1" | grep -oE '<(script|link)[[:space:]][^>]*>' \
    | sed -nE "s/.*[[:space:]](src|href)=[\"']([^\"']+)[\"'].*/\2/p" \
    | grep -E '^[^?#]*\.(css|m?js)([?#]|$)' || true
}
