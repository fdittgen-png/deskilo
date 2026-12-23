// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../providers/attention_providers.dart';

/// What the number of the alerts is made of: "2 to decide, 4 new", or only what is new where nothing is to decide. The
/// button in the bar and the page say it with these words, so they never differ.
String attentionWords(AppLocalizations l10n, AttentionCounts counts) => counts.pending == 0
    ? l10n.eventsNewCount(counts.updates)
    : l10n.uxAttentionSummary(counts.updates, counts.pending);
