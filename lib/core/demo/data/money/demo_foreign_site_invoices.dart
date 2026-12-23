// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../features/money/domain/foreign_site_invoices.dart';

/// The Demo's businesses issue from their own country only: the list is there, and empty.
class DemoForeignSiteInvoicesRepository implements ForeignSiteInvoicesRepository {
  const DemoForeignSiteInvoicesRepository();

  @override
  Future<ForeignSiteInvoicePage?> fetchPage(String workspaceId, {String? before}) async =>
      const ForeignSiteInvoicePage();
}
