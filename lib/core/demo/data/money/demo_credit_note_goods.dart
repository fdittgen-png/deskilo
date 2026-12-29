// SPDX-License-Identifier: AGPL-3.0-or-later
import 'demo_deliveries_domain.dart';

/// The Demo as a server of before: cancelling a credit note asks nothing about its goods, and they stay where they lie.
class DemoCreditNoteGoods implements CreditNoteGoodsPort {
  const DemoCreditNoteGoods();

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) async => null;
}
