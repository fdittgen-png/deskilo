// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- what is happening in the house today, on the Overview: cards the
// workspace names here and the app gives (lib/app/overview_today_wiring.dart)
// from the features that own the data (the day's reservations, the plan's
// places), so the Overview imports neither of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Today cards, in the order they are drawn, each given the business. The
/// Overview shows them only for a business with places and a reader who may see
/// everyone's reservations. None until the app gives them.
final overviewTodayCardsProvider = Provider<List<Widget Function(String workspaceId)>>(
  (ref) => const [],
);
