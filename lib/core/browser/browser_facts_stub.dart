// SPDX-License-Identifier: AGPL-3.0-or-later
import 'browser_facts.dart';

/// Not a browser: no facts.
BrowserFacts? readBrowserFacts() => null;

/// Not a browser: the focus is never left on an empty page.
bool browserFocusOnNothing() => false;
