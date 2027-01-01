// SPDX-License-Identifier: AGPL-3.0-or-later
// The start file of the app page. Flutter fills in its loader and what it knows about this build; the page's own status
// (boot_status.js) then counts the files of the start and lets the loader begin when they have arrived.
{{flutter_js}}
{{flutter_build_config}}

// A browser may still hold the status script of an earlier build: the app then starts without a count.
if (window.deskiloBootStatus && window.deskiloBootStatus.page && window.deskiloBootStatus.page.follow) {
  window.deskiloBootStatus.page.follow(_flutter);
}
_flutter.loader.load();
