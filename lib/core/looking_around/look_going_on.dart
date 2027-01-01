// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asked at the start of the web app, before there is a provider; it belongs to the first download and reaches nothing else of a visit.
import '../time/clock.dart' show SystemClock;
import 'data/look_visit.dart';
import 'look_tab.dart';

/// Whether a visit to the made-up businesses goes on in this tab.
bool lookVisitGoesOn() => LookVisit.fromTab(readLookTab(), const SystemClock().now()) != null;
