// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped outside in the Demo and in tests, by the server's rules. Nothing leaves the Demo, so a visit begins with none but the
// one invoice e-mail its outbox holds without an answer.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/workspace/domain/stopped_outside.dart';
import '../../codes/dk_code.dart';
import '../demo_space_ids.dart';
import 'money/demo_outbox.dart';

/// One thing on its way out: until [open] is false it waits, and [tries] says that it is still tried by itself.
typedef OutsideFact = ({StoppedSource source, StoppedOutside row, bool open, bool tries});

/// Holds what is on its way and answers as the server does.
class FakeStoppedOutside implements StoppedOutsideRepository {
  FakeStoppedOutside({required this.now, this.facts = const [], this.servers = const [], this.mails});

  /// The hour an answer is overdue at: the Demo's own, or that of the test.
  final DateTime Function() now;
  List<OutsideFact> facts;
  List<RefusedStatuses> servers;

  /// The invoice e-mails of a business that nobody can confirm, where an outbox holds them.
  final List<StoppedOutside> Function(String workspaceId)? mails;

  /// What was settled, the newest first.
  final settledOnes = <SettledStatuses>[];

  /// The servers the messages were sent to again, in order.
  final sentAgain = <String>[];

  @override
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source) async => [
    for (final f in facts)
      if (f.source == source && f.open && !f.tries && _late(f)) f.row,
    if (source == StoppedSource.invoiceMails) ...?mails?.call(workspaceId),
  ];

  /// Whether the answer of [f] is overdue; only a card payment and a signature are waited for.
  bool _late(OutsideFact f) => switch (f.source) {
    StoppedSource.cardPayments || StoppedSource.tillSignatures =>
      !(f.row.since ?? DateTime.utc(0)).isAfter(now().subtract(stoppedAnswerAfter)),
    _ => true,
  };

  @override
  Future<List<RefusedStatuses>> refused() async => servers;

  @override
  Future<StatusesAgain> sendAgain(String id) async {
    final of = servers.where((s) => s.id == id).toList();
    final go = of.where((s) => s.again).toList();
    servers = [for (final s in servers) if (!go.contains(s)) s];
    sentAgain.addAll([for (final s in go) s.id]);
    return (again: go.fold(0, (a, s) => a + s.count), late: of.where((s) => !s.again).fold(0, (a, s) => a + s.count));
  }

  /// Takes the servers whose messages these are off the list and keeps the note; refuses a note without words or one too long.
  @override
  Future<int> settle(List<String> messages, String note) async {
    final kept = note.trim();
    if (kept.isEmpty) throw _refusedNote('settle_note_missing');
    if (kept.length > settledNoteLength) throw _refusedNote('settle_note_too_long');
    final done = servers.where((s) => s.messages.any(messages.contains)).toList();
    servers = [for (final s in servers) if (!done.contains(s)) s];
    settledOnes.insertAll(0, [
      for (final s in done)
        SettledStatuses(server: s.server, count: s.count, note: kept, kind: s.kind, who: 'Ada Lindqvist', at: now()),
    ]);
    return done.fold<int>(0, (a, s) => a + s.count);
  }

  /// The refusal of the server about a note, by its [reason].
  static PostgrestException _refusedNote(String reason) =>
      PostgrestException(message: 'note', code: DkCode.dkn02, details: jsonEncode({'reason': reason}));

  @override
  Future<List<SettledStatuses>> settled() async => settledOnes;
}

/// What stopped outside in the Demo: the invoice e-mails of [outbox] without an answer, in the first business. [changed] is told
/// when the visitor has said whether one arrived.
FakeStoppedOutside demoStoppedOutside(DemoOutbox outbox, void Function() changed) {
  outbox.onDecided = changed;
  return FakeStoppedOutside(
    now: () => outbox.now,
    mails: (workspaceId) => [
      if (workspaceId == demoFirstSpaceId)
        for (final (:mail, :number, :minor, :currency) in outbox.unconfirmedInvoices)
          StoppedOutside(
            what: StoppedKind.invoice,
            since: mail.at,
            label: number,
            minor: minor,
            currency: currency,
            target: mail.invoiceId,
            id: mail.attemptId,
          ),
    ],
  );
}
