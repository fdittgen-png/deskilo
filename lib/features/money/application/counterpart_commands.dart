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

  /// Accepts the change [ask] that was shown.
  Future<CommandOutcome<void>> acceptChange(String workspaceId, CounterpartAsk ask) => _ask(
    ('accept change', workspaceId, ask.id, ask.number),
    (request) => _repository.acceptChange(workspaceId, ask, requestId: request),
  );

  /// Refuses the change [ask] that was shown with [reason]; another reason is another intent.
  Future<CommandOutcome<void>> refuseChange(String workspaceId, CounterpartAsk ask, String reason) => _ask(
    ('refuse change', workspaceId, ask.id, ask.number, reason),
    (request) => _repository.refuseChange(workspaceId, ask, reason: reason, requestId: request),
  );

  /// Asks the seller to change revision [revision] of the sent order [id] to [lines], wanted on [wantedOn]; anything
  /// typed otherwise is another intent.
  Future<CommandOutcome<void>> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
  }) => _ask(
    ('wish', workspaceId, id, revision, lines.join('\n'), wantedOn),
    (request) => _repository.wish(
      workspaceId,
      id,
      revision: revision,
      lines: lines,
      wantedOn: wantedOn,
      requestId: request,
    ),
  );

  /// Takes what the other document of [order] states, as it was shown, into the own one.
  Future<CommandOutcome<void>> takeTheirs(String workspaceId, Counterpart order) {
    final digest = order.sync?.theirs?.digest ?? '';
    return _ask(
      ('take', workspaceId, order.id, digest),
      (request) => _repository.takeTheirs(workspaceId, order.id, digest: digest, requestId: request),
    );
  }

  /// Sends what the own document of the order [id] states to the other business.
  Future<CommandOutcome<void>> sendMine(String workspaceId, String id) => _ask(
    ('send', workspaceId, id),
    (request) => _repository.sendMine(workspaceId, id, requestId: request),
  );

  /// Switches [on] or off at the own link [linkId] that what the linked business sends is taken over by itself.
  Future<CommandOutcome<LinkAutoAccept?>> setAutoAccept(String workspaceId, String linkId, {required bool on}) => _ask(
    ('auto', workspaceId, linkId, on),
    (request) => _repository.setAutoAccept(workspaceId, linkId, on: on, requestId: request),
  );

  /// Sets up to where a change is taken over by itself at the own link [linkId].
  Future<CommandOutcome<void>> setAutoLimit(String workspaceId, String linkId, LinkAutoLimit limit) => _ask(
    ('limit', workspaceId, linkId, limit.percentTenths, limit.cents),
    (request) => _repository.setAutoLimit(workspaceId, linkId, limit, requestId: request),
  );

  /// Confirms the notice about the limit at the own link [linkId].
  Future<CommandOutcome<void>> confirmAutoLimit(String workspaceId, String linkId) => _ask(
    ('limit-seen', workspaceId, linkId),
    (request) => _repository.confirmAutoLimit(workspaceId, linkId, requestId: request),
  );

  /// Runs [act] under the request kept for [intent], and lets it go once the server said yes or no.
  Future<CommandOutcome<T>> _ask<T>(Object intent, Future<T> Function(String request) act) async {
    final request = _open[intent] ??= newRequestId();
    final outcome = await runCommand(() => act(request), what: 'an order of linked businesses');
    if (outcome is! CommandUnreached<T>) _open.remove(intent);
    return outcome;
  }
}
