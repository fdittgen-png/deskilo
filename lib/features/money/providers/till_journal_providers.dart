// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/till_journal_period.dart';

/// The port and its types, and the chain they hold, for a Demo or a test that answers in its place.
export '../domain/till_journal.dart';
export '../domain/till_journal_manifest.dart';
export '../domain/till_journal_period.dart';
export '../domain/till_journal_signature.dart' show tillJournalKeyFingerprint;

/// #4371 -- the French till journal's server: its month and year closes and their archives. The app wires the live one
/// (`tillJournalPortFromApp`); the Demo and the tests replace it.
final tillJournalPortProvider = Provider<TillJournalPort>(
  (ref) =>
      throw UnimplementedError('the till journal port is wired by the app'),
);

/// #4371 -- the month and year closes made so far, the latest first; read again when the journal screen opens or a close is made.
final tillPeriodClosesProvider = FutureProvider.autoDispose
    .family<List<TillPeriodClose>, String>(
      (ref, workspaceId) =>
          ref.watch(tillJournalPortProvider).closes(workspaceId),
      retry: (_, _) => null,
      name: 'tillPeriodClosesProvider',
    );
