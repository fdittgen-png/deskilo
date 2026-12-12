// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- what whoever manages the services does to the products: add one, change it, archive it, bring it
// back. The server decides (1073, 1077); what it refused is told by one of three reasons, never by its sentence.
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/guarded.dart';
import '../domain/session_products.dart';
import 'session_refused.dart';

/// Why a change of a product was not made.
enum SessionProductRefusal {
  /// Another active product is already sold as that services-catalogue item.
  itemTaken,

  /// Someone changed the product since it was read: read it again.
  moved,

  /// Anything else: no right, no connection, the session passes off, a rule of the server.
  failed,
}

class SessionProductCommands {
  const SessionProductCommands(this._repository);

  final SessionProductRepository _repository;

  /// A new product (no [id]) or the new terms of [id], read at [expectedRevision].
  Future<SessionRefused<SessionProductRefusal>?> save(
    String workspaceId,
    SessionProductDraft draft, {
    String? id,
    int? expectedRevision,
  }) => _do(
    'save session product failed',
    () => _repository.saveProduct(
      workspaceId,
      draft.normalised,
      id: id,
      expectedRevision: expectedRevision,
    ),
  );

  /// Archives the product (no new sale; what is held stays), or brings it back.
  Future<SessionRefused<SessionProductRefusal>?> setActive(
    String workspaceId,
    SessionProduct product, {
    required bool active,
  }) => _do(
    'archive session product failed',
    () => _repository.setProductActive(
      workspaceId,
      product.id,
      active: active,
      expectedRevision: product.revision,
    ),
  );

  Future<SessionRefused<SessionProductRefusal>?> _do(
    String message,
    Future<Object?> Function() action,
  ) async {
    Object? refused;
    final problem = await guardSave(
      domain: 'sessions',
      message: message,
      action: () async {
        await action();
      },
      problem: (e) => switch (refused = e) {
        _ when serverErrorCode(e) == sessionProductMovedCode => SessionProductRefusal.moved.name,
        _ when serverErrorCode(e) == PgCode.uniqueViolation =>
          SessionProductRefusal.itemTaken.name,
        _ => SessionProductRefusal.failed.name,
      },
    );
    return problem == null
        ? null
        : SessionRefused(SessionProductRefusal.values.byName(problem), refused);
  }
}
