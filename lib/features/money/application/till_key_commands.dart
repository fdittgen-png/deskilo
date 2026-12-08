// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P4 -- naming the till item that sells a carnet or a day package. The server decides (1123); what it refused is
// told by one reason, never by its sentence.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/guarded.dart';
import '../domain/use_catalogue.dart';

class TillKeyCommands {
  const TillKeyCommands(this._repository);

  final UseCatalogueRepository _repository;

  /// Names [itemId] the till item that sells [entry] of [workspaceId], or none when null; null when done.
  Future<TillKeyRefusal?> set(
    String workspaceId,
    CatalogueEntry entry,
    String? itemId,
  ) async {
    final problem = await guardSave(
      domain: 'money',
      message: 'name a till key failed',
      action: () => _repository.setTillItem(workspaceId, entry.id, itemId),
      problem: (e) =>
          switch ((serverErrorCode(e), serverErrorDetails(e) ?? '')) {
            (DkCode.dko16, final d) when d.contains('item_taken') =>
              TillKeyRefusal.itemTaken.name,
            (DkCode.dko16 || DkCode.dkn01, final d)
                when d.contains('not_allowed') || d.contains('useCatalogue') =>
              TillKeyRefusal.notAllowed.name,
            _ => TillKeyRefusal.failed.name,
          },
    );
    return problem == null ? null : TillKeyRefusal.values.byName(problem);
  }
}
