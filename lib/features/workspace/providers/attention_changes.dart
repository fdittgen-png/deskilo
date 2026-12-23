// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of work a change of the business can have touched. The number
// in the menu stands on every page, so it keeps what each source of What
// needs you answered and reads only the touched ones again. This file says
// which changes it hears of, which of them make it read, and which sources
// one change touches.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/invalidation_map.dart';
import '../../../core/realtime/realtime_wiring.dart';
import 'attention_sources.dart';

/// How long the menu's count waits after the last change before it reads.
///
/// One save arrives as several changes (its entry, its invoice, its event),
/// and a person who matches bank lines makes the next one within seconds: the
/// count reads when they pause, not between two of their writes.
const menuCountQuiet = Duration(seconds: 5);

/// The least time between two readings of the menu's count, and the longest a
/// change waits for one.
///
/// The number leads to a page that is always current, so it may be this far
/// behind; a busy desk then costs two readings a minute, not one per write.
const menuCountRest = Duration(seconds: 30);

/// How old the answer of a source may grow that no table reports on
/// ([unheardSourcesProvider]) before a reading takes that source along.
///
/// Such work (a stock count, a request about a person's data) is rare and
/// waits for days, so its number may be this far behind while the business is
/// busy, at a cost that does not grow with the changes.
const menuCountUnheard = Duration(minutes: 5);

/// The tables whose change makes the count read: the ones that bring new
/// work or settle it, and the signal that changes may have been missed.
const _readingTables = {
  'events',
  'ledger_entries',
  'invoices',
  'payment_intents',
  kResyncSignal,
};

/// The tables whose change only marks its sources, for the next reading: a
/// save of the settings or a booking is frequent and seldom changes what
/// waits, and a new member or a decision comes with an event that makes the
/// count read.
const _markingTables = {
  'members',
  'reservations',
  'workspaces',
  'levels',
  'services',
  'validation_policies',
  'event_decisions',
  'conversations',
  'conversation_participants',
};

/// Every table the menu's count hears of, each declared with
/// [attentionChangeProvider] in the workspace's invalidations.
const attentionTables = {..._readingTables, ..._markingTables};

/// Whether a change of [table] makes the count read, rather than only mark
/// the sources it touched.
bool readsAfter(String table) => _readingTables.contains(table);

/// The sign that a table changed: it holds nothing and is renewed whenever
/// the table is invalidated, by the change feed or by this app's own write.
/// The count listens to it, since a provider invalidated directly is not told
/// which table was the reason.
final attentionChangeProvider = Provider.family<Object, String>(
  (ref, table) => Object(),
  name: 'attentionChangeProvider',
);

/// The tables that touch a source although none of its
/// [AttentionSource.reads] is declared for them, by the source's id. Given by
/// lib/app, which knows the features' sources; none until then.
final attentionTablesProvider = Provider<Map<String, Set<String>>>(
  (ref) => const {},
);

/// The ids of the sources a change of [table] touched: those with a read the
/// table invalidates and those [attentionTablesProvider] names for it. After
/// missed changes, every source, because nobody can say which.
Set<String> sourcesTouchedBy(Ref ref, String table) {
  final sources = ref.read(attentionSourcesProvider);
  if (table == kResyncSignal) return {for (final s in sources) s.id};
  final stale = ref.read(invalidationLookupProvider)(table).providers.toSet();
  final named = ref.read(attentionTablesProvider);
  return {
    for (final s in sources)
      if (s.reads.any(stale.contains) ||
          (named[s.id]?.contains(table) ?? false))
        s.id,
  };
}

/// The ids of the sources that no table of [attentionTables] touches: nothing
/// tells the app when their work changes on another device.
final unheardSourcesProvider = Provider<Set<String>>((ref) {
  final heard = {
    for (final table in attentionTables)
      if (table != kResyncSignal) ...sourcesTouchedBy(ref, table),
  };
  return {
    for (final s in ref.watch(attentionSourcesProvider))
      if (!heard.contains(s.id)) s.id,
  };
});
