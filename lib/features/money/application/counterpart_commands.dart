// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/counterpart.dart';

/// Proposes, accepts and sends back the orders two linked businesses share. One intent keeps one request until an answer
/// came: pressed again after a lost answer it is the same request, so nothing is made twice.
class CounterpartCommands {
  /// Sends through [_repository].
  CounterpartCommands(this._repository);

  final CounterpartRepository _repository;

  /// The requests without an answer, by what they ask.
  final Map<Object, String> _open = {};

  /// Sends [revision] of the document [documentId] to the linked business [partnerId]; another business is another intent.
  Future<CommandOutcome<void>> propose(
    String workspaceId,
    CounterpartKind kind,
    String documentId, {
    required String partnerId,
    required int revision,
  }) => _ask(
    ('propose', workspaceId, kind, documentId, partnerId, revision),
    (request) => _repository.propose(
      workspaceId,
      kind,
      documentId,
      partnerId: partnerId,
      revision: revision,
      requestId: request,
    ),
  );

  /// Accepts the version of [proposal] that was shown.
  Future<CommandOutcome<MadeCounterpart>> accept(String workspaceId, Counterpart proposal) => _ask(
    ('accept', workspaceId, proposal.id, proposal.version),
    (request) => _repository.accept(workspaceId, proposal.id, version: proposal.version, requestId: request),
  );

  /// Sends the version of [proposal] that was shown back with [reason]; another reason is another intent.
  Future<CommandOutcome<void>> refuse(String workspaceId, Counterpart proposal, String reason) => _ask(
    ('refuse', workspaceId, proposal.id, proposal.version, reason),
    (request) =>
        _repository.refuse(workspaceId, proposal.id, version: proposal.version, reason: reason, requestId: request),
  );

  /// Makes the line [lineId] of [proposal] an item.
  Future<CommandOutcome<AddedItem>> addItem(String workspaceId, Counterpart proposal, String lineId) => _ask(
    ('item', workspaceId, proposal.id, lineId),
    (request) =>
        _repository.addItem(workspaceId, proposal.id, lineId, version: proposal.version, requestId: request),
  );

  /// Runs [act] under the request kept for [intent], and lets it go once the server said yes or no.
  Future<CommandOutcome<T>> _ask<T>(Object intent, Future<T> Function(String request) act) async {
    final request = _open[intent] ??= newRequestId();
    final outcome = await runCommand(() => act(request), what: 'an order of linked businesses');
    if (outcome is! CommandUnreached<T>) _open.remove(intent);
    return outcome;
  }
}
