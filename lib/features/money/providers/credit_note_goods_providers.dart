// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a credit note brought in and still lies here, for the question of its cancellation.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_credit_note_goods.dart';
import '../domain/credit_note_goods.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../domain/credit_note_goods.dart';

/// Reads the goods of a credit note.
final creditNoteGoodsPortProvider = Provider<CreditNoteGoodsPort>(
  (ref) => SupabaseCreditNoteGoods(ref.watch(moneyClientProvider)),
);

/// The goods of one credit note that lie here; null where the server does not ask the question. A failure stays one: it
/// never reads as "no goods".
final goodsOfCreditNoteProvider = FutureProvider.autoDispose
    .family<List<GoodsOfCreditNote>?, ({String workspaceId, String invoiceId})>(
      (ref, key) => ref.watch(creditNoteGoodsPortProvider).ofCreditNote(key.workspaceId, key.invoiceId),
      retry: (_, _) => null,
      name: 'goodsOfCreditNoteProvider',
    );
