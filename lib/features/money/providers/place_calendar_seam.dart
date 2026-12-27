// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from a place of a lease to its calendar. The composition root (lib/app) wires the calendar behind it for whoever may
// open the places there; with nothing wired, or for anybody else, there is no way and no link is shown.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/places/plan_places.dart';

/// Opens the calendar on [place] and the week of [day].
typedef PlaceCalendarOpener = void Function(BuildContext context, PlaceRef place, DateTime day);

final placeCalendarOpenerProvider = Provider<PlaceCalendarOpener?>((ref) => null);
