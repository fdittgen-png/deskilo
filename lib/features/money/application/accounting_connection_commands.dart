// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door for the accounting connections, their mappings and the log
// of what a file carried. The server decides who may (manageBilling to
// connect and map, exportData to log, the accountingConnectors flag for
// all) and holds every secret; this refuses only what cannot be right, so
// a form names the field before anything is sent.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/accounting_connection.dart';
import '../domain/accounting_delivery_run.dart';


/// Why a mapping cannot be saved as picked.
enum MapDraftProblem { key, remote, local }

/// The problem of [draft], or null when it can be sent.
MapDraftProblem? mapDraftProblem(AccountingMapDraft draft) {
  if (draft.localId == null || draft.localId!.isEmpty) {
    return MapDraftProblem.local;
  }
  if (!accountingMapKeyValid(draft.kind, draft.key.trim())) {
    return MapDraftProblem.key;
  }
  if (draft.remoteId.trim().isEmpty && draft.remoteCode.trim().isEmpty) {
    return MapDraftProblem.remote;
  }
  return null;
}

/// Whether [token] has a length the server keeps; it says so first, so a
/// form names the field before anything is sent.
bool _tokenFits(String token) {
  final n = token.trim().length;
  return n >= accountingTokenLength.min && n <= accountingTokenLength.max;
}

class AccountingConnectionCommands {
  const AccountingConnectionCommands(this._repository);

  final AccountingConnectionRepository _repository;

  /// #3336 — whether the connectors admit new work (0692).
  Future<CapabilityState> capabilityState(String workspaceId) =>
      _repository.fetchCapabilityState(workspaceId);

  /// Moves the state from [from] to [to] with [reason] (trimmed and cut to
  /// what the server keeps); null when nothing was sent: the move is not one
  /// the contract allows [owner], or a reason it needs was not given.
  Future<CapabilityState?> moveCapability(
    String workspaceId, {
    required CapabilityStateKind from,
    required CapabilityStateKind to,
    required String reason,
    required bool owner,
  }) async {
    final why = reason.trim();
    if (!capabilityMoves(from, owner: owner).contains(to)) return null;
    if (capabilityMoveNeedsReason(from, to) && why.isEmpty) return null;
    return _repository.setCapabilityState(
      workspaceId,
      to,
      why.length <= capabilityReasonWidth
          ? why
          : why.substring(0, capabilityReasonWidth),
    );
  }

  /// How the server's refusal of a move is worded on the screen.
  static CapabilityRefusal refusalOf(Object error) {
    final text = (serverErrorMessage(error) ??
            (error is StateError ? error.message : ''))
        .toLowerCase();
    if (text.contains('unresolved')) return CapabilityRefusal.unresolved;
    if (text.contains('only the owner')) return CapabilityRefusal.owner;
    if (text.contains('switched off')) return CapabilityRefusal.switchedOff;
    return CapabilityRefusal.other;
  }

  /// Opens a connection to [targetId] for [issuerSiteId] reached with
  /// [token]; null when the token is too short (nothing is sent).
  Future<AccountingConnection?> connectWithToken(
    String workspaceId, {
    required String issuerSiteId,
    required String targetId,
    required String displayName,
    required String token,
    required String remoteTenantId,
  }) async {
    if (!_tokenFits(token)) return null;
    final opened = await _repository.openTokenConnection(
      workspaceId,
      issuerSiteId: issuerSiteId,
      targetId: targetId,
      displayName: displayName.trim(),
    );
    return _repository.setToken(
      opened.id,
      token: token.trim(),
      remoteTenantId: remoteTenantId.trim(),
    );
  }

  /// Replaces the token of an existing token connection, for the company
  /// it recorded; null when the token does not fit, or the connection
  /// delivered without a recorded company (#2370: another company is a new
  /// connection).
  Future<AccountingConnection?> replaceToken(
    AccountingConnection connection, {
    required String token,
  }) async {
    if (!_tokenFits(token) || !connection.tokenRotatable) return null;
    return _repository.setToken(
      connection.id,
      token: token.trim(),
      remoteTenantId: connection.remoteTenantId,
    );
  }

  Future<SignInStart> startSignIn(
    String workspaceId, {
    required String issuerSiteId,
    required String targetId,
    required String displayName,
    String? connectionId,
  }) => _repository.startSignIn(
    workspaceId,
    issuerSiteId: issuerSiteId,
    targetId: targetId,
    displayName: displayName.trim(),
    connectionId: connectionId,
  );

  /// #3906 — completes a target's sign-in the app was handed back.
  Future<SignInCompletion> completeSignIn(SignInReturn back) =>
      _repository.completeSignIn(back);

  Future<void> refresh(String connectionId) =>
      _repository.refresh(connectionId);

  Future<AccountingConnection> revoke(String connectionId) =>
      _repository.revoke(connectionId);

  /// Saves [draft]; null when [mapDraftProblem] names a problem.
  Future<AccountingConnection?> saveMap(
    String connectionId,
    AccountingMapDraft draft,
  ) async {
    if (mapDraftProblem(draft) != null) return null;
    return _repository.saveMap(
      connectionId,
      AccountingMapDraft(
        kind: draft.kind,
        key: draft.key.trim(),
        remoteId: draft.remoteId.trim(),
        remoteCode: draft.remoteCode.trim(),
        remoteName: draft.remoteName.trim(),
        localId: draft.localId,
      ),
    );
  }

  Future<AccountingConnection> deleteMap(String mapId) =>
      _repository.deleteMap(mapId);

  /// Delivers the postings of [year] up to [today] to [connection], one
  /// month per run. The first month the server refuses as a whole ends the
  /// run: [DeliveryRunStopped] names that month, its reason and what the
  /// months before it delivered, which stays delivered.
  Future<DeliveryRun> deliverYear(
    AccountingConnection connection,
    int year,
    DateTime today,
  ) async {
    var done = const DeliveryRunDone([]);
    for (final month in deliveryMonths(year, today)) {
      final run = await _repository.deliver(
        connection.id,
        from: month.from,
        to: month.to,
      );
      if (run is! DeliveryRunDone) {
        return DeliveryRunStopped(reason: run, month: month.from, before: done);
      }
      done = done.then(run);
    }
    return done;
  }

  /// Delivers the document of [delivery] again: the server reads an
  /// unknown outcome back before it creates anything.
  Future<DeliveryRun> redeliver(AccountingDelivery delivery) {
    final connectionId = delivery.connectionId;
    if (connectionId == null) {
      throw StateError('a file delivery is handed out again as a file');
    }
    return _repository.deliver(
      connectionId,
      from: delivery.eventDate,
      to: delivery.eventDate,
      document: (kind: delivery.documentKind, id: delivery.documentId),
    );
  }

  /// #2378 — the Transfers list of the calendar [year]: every file handed
  /// out and every connection delivery, as the accountant's handoff report
  /// quotes them beside the file.
  Future<AccountingTransfers> yearTransfers(String workspaceId, int year) =>
      _repository.fetchTransfers(
        workspaceId,
        DateTime(year),
        DateTime(year, 12, 31),
      );

  /// Records the documents the generic journal of [postings] carried in
  /// the logged file [bookExportId], one delivery each, for the issuer
  /// that keeps the book. The file is the accountant's already: a failed
  /// record is traced and never turns the export into a failure.
  Future<FileDeliveryOutcome?> logJournalFile(
    String workspaceId, {
    required String bookExportId,
    required String targetId,
    required String issuerSiteId,
    required List<Posting> postings,
  }) async {
    try {
      return await _repository.recordFileDeliveries(
        workspaceId,
        targetId: targetId,
        issuerSiteId: issuerSiteId,
        bookExportId: bookExportId,
        documents: genericJournalDocuments(postings),
      );
    } on Exception catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'the documents of the accounting file were not logged',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
