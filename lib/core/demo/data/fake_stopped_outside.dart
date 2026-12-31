// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped outside in the Demo and in tests, by the server's rules. Nothing leaves the Demo, so a visit begins with none.
import '../../../features/workspace/domain/stopped_outside.dart';

/// One thing on its way out: until [open] is false it waits, and [tries] says that it is still tried by itself.
typedef OutsideFact = ({StoppedSource source, StoppedOutside row, bool open, bool tries});

/// Holds what is on its way and answers as the server does.
class FakeStoppedOutside implements StoppedOutsideRepository {
  FakeStoppedOutside({required this.now, this.facts = const [], this.servers = const []});

  /// The real time.
  final DateTime Function() now;
  List<OutsideFact> facts;
  List<RefusedStatuses> servers;

  /// The servers the messages were sent to again, in order.
  final sentAgain = <String>[];

  @override
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source) async => [
    for (final f in facts)
      if (f.source == source && f.open && !f.tries && _late(f)) f.row,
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
}
