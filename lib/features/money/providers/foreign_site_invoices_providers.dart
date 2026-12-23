// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/supabase_foreign_site_invoices.dart';
import '../domain/foreign_site_invoices.dart';
import 'credit_providers.dart';

part 'foreign_site_invoices_providers.g.dart';

/// Where the invoices issued from a site that needs a business of its own are read.
@Riverpod(keepAlive: true)
ForeignSiteInvoicesRepository foreignSiteInvoicesRepository(Ref ref) =>
    SupabaseForeignSiteInvoicesRepository(ref.watch(moneyClientProvider));

/// The invoices read so far for one business; null when this server has no such list or the reader may not see it.
@riverpod
class ForeignSiteInvoices extends _$ForeignSiteInvoices {
  @override
  Future<ForeignSiteInvoicePage?> build(String workspaceId) =>
      ref.watch(foreignSiteInvoicesRepositoryProvider).fetchPage(workspaceId);

  /// Reads the next page and adds it; a failed read throws and leaves what was read.
  Future<void> more() async {
    final read = state.value;
    if (read == null || read.next == null) return;
    final later = await ref.read(foreignSiteInvoicesRepositoryProvider).fetchPage(workspaceId, before: read.next);
    if (!ref.mounted || later == null) return;
    state = AsyncData(read.followedBy(later));
  }
}
