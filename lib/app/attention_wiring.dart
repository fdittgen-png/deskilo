// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you, from the features that own the work: the workspace gives
// its own sources, the events', money's, the stock's, the people's, the
// assistant's and the person's own ("Yours") are built beside this file from
// their features' reads, and
// they are composed here, where the features are, so the workspace imports
// none of them (as overview_today_wiring.dart does for the Today cards).
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/privacy/recording_providers.dart' show recordingPrivacyProvider;
import '../features/workspace/data/supabase_waiting_figures.dart';
import '../features/workspace/providers/attention_changes.dart';
import '../features/workspace/providers/attention_providers.dart' show pageDrawnProvider;
import '../features/workspace/providers/attention_sources.dart';
import '../features/workspace/providers/waiting_figures.dart';
import '../features/workspace/providers/workspace_attention_sources.dart';
import '../features/workspace/providers/workspace_providers.dart' show selectedWorkspaceClientProvider;
import 'attention_decision_words.dart';
import 'attention_sources/absence_attention_source.dart';
import 'attention_sources/customer_kind_attention_source.dart';
import 'attention_sources/event_attention_source.dart';
import 'attention_sources/installation_attention_sources.dart';
import 'attention_sources/money_attention_sources.dart';
import 'attention_sources/money_review_attention_sources.dart';
import 'attention_sources/payments_left_open_attention_source.dart';
import 'attention_sources/people_attention_sources.dart';
import 'attention_sources/stock_attention_sources.dart';
import 'attention_sources/stopped_outside_attention_sources.dart';
import 'attention_sources/yours_attention_sources.dart';
import 'attention_writes.dart';

/// Puts the sources of What needs you in a scope's overrides (main.dart, the
/// demo container, the test helpers). A decision on one event comes first,
/// so when it and a count name the same person the decision keeps them.
final List<Override> attentionFromFeatures = [
  attentionSourcesProvider.overrideWithValue([
    pendingDecisionsAttention,
    ...workspaceAttentionSources,
    ...moneyAttentionSources,
    ...moneyReviewAttentionSources,
    customerKindsAttention,
    paymentsLeftOpenAttention,
    ...stoppedOutsideAttentionSources,
    ...stockAttentionSources,
    ...peopleAttentionSources,
    openSessionsAttention,
    ...installationAttentionSources,
    ...yoursAttentionSources,
  ]),
  attentionQuestionProvider.overrideWithValue(attentionQuestion),
  attentionTablesProvider.overrideWithValue(_attentionTables),
  attentionWritesProvider.overrideWithValue(attentionWrites),
  // While the app is filmed a sender carries the invented name the pages give it, which only the list knows.
  sourcesReadByListProvider.overrideWith((ref) => {if (ref.watch(recordingPrivacyProvider)) 'linkedInvoices'}),
];

/// Has the figures of What needs you come from the server of the open business, in one read (main.dart). Not in the Demo, which
/// has no server: there each source reads its own list.
final Override waitingFiguresFromServer = waitingFiguresProvider.overrideWith(
  (ref) => SupabaseWaitingFigures(ref.watch(selectedWorkspaceClientProvider)),
);

/// Has What needs you ask after the page that is being drawn (main.dart). An app that draws nothing, in the background, does not
/// wait for a frame.
final Override attentionAfterThePage = pageDrawnProvider.overrideWithValue(() async {
  final binding = SchedulerBinding.instance;
  if (binding.framesEnabled) await binding.endOfFrame;
});

/// The tables that touch a source beyond those its own reads are declared
/// for, by the source's id: what the menu's count reads again after a change
/// of one of them.
///
/// A source that is neither here nor reads something a table invalidates (the
/// inbox of e-invoices, the stock counts, the requests about a person's data)
/// has no change feed: the count takes its new answer from the Overview and
/// from What needs you, and reads it itself after changes that may have been
/// missed.
const _attentionTables = {
  // the row of the business says both
  'features': {'workspaces'},
  'language': {'workspaces'},
  // the legal identity may state one kind for every customer
  'customerKinds': {'workspaces'},
  // a payment confirmed, an invoice matched, cancelled or carried by another one
  'paymentsLeftOpen': {'ledger_entries', 'payment_intents', 'invoice_matches', 'invoices'},
  // money received and not yet assigned to an invoice
  'invoicing': {'ledger_entries'},
  // a rental made, cancelled, or taken by an invoice
  'rentals': {'reservations', 'invoices'},
  // an absence is approved as an event; a session given to somebody else is read again with What needs you itself
  'openSessions': {'events'},
  // a place paid and a line matched are both booked as an entry
  'openClassPlaces': {'ledger_entries'},
  'bankLines': {'ledger_entries'},
  'myDocuments': {'invoices'},
  // the notice that an item runs low is an event
  'stockLow': {'events'},
  // somebody not known to the person yet opened a conversation with them
  'messageRequests': {'conversations', 'conversation_participants'},
};
