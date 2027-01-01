// SPDX-License-Identifier: AGPL-3.0-or-later

/// What the tab keeps of a visit: nothing, outside a browser.
String? readLookTab() => null;

/// Keeps [visit] in the tab; null forgets it.
void writeLookTab(String? visit) {}

/// Asks search engines not to list this page, or takes that back.
void keepOutOfSearch({required bool out}) {}
