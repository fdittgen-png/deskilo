// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you, from the features that own the work: the workspace gives
// its own sources, the events', money's, the stock's, the people's, the
// assistant's and the person's own ("Yours") are built beside this file from
// their features' reads, and
// they are composed here, where the features are, so the workspace imports
// none of them (as overview_today_wiring.dart does for the Today cards).
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/workspace/providers/attention_sources.dart';
import '../features/workspace/providers/workspace_attention_sources.dart';
import 'attention_sources/event_attention_source.dart';
import 'attention_sources/installation_attention_sources.dart';
import 'attention_sources/money_attention_sources.dart';
import 'attention_sources/money_review_attention_sources.dart';
import 'attention_sources/people_attention_sources.dart';
import 'attention_sources/stock_attention_sources.dart';
import 'attention_sources/yours_attention_sources.dart';

/// Puts the sources of What needs you in a scope's overrides (main.dart, the
/// demo container, the test helpers). A decision on one event comes first,
/// so when it and a count name the same person the decision keeps them.
final List<Override> attentionFromFeatures = [
  attentionSourcesProvider.overrideWithValue([
    pendingDecisionsAttention,
    ...workspaceAttentionSources,
    ...moneyAttentionSources,
    ...moneyReviewAttentionSources,
    ...stockAttentionSources,
    ...peopleAttentionSources,
    ...installationAttentionSources,
    ...yoursAttentionSources,
  ]),
];
