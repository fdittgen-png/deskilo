// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/credit_note_goods.dart';

/// A server of before: it does not know what a credit note brought in, so cancelling one asks nothing.
class NoCreditNoteGoods implements CreditNoteGoodsPort {
  const NoCreditNoteGoods();

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) async => null;
}
