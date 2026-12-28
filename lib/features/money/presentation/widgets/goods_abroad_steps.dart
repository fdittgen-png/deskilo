// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goods for a customer abroad lack before they are without VAT, each with the way to fill it in from the notice, or with
// who can do it; and why goods that are refused are refused.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/goods_abroad.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_vat_number_providers.dart';
import '../screens/money_view_data.dart' show MoneyViewData;
import 'billing_customer_opener.dart';
import 'customer_vat_numbers_section.dart' show shownVatId, showsVatNumbersOf;

/// The place where a missing fact is filled in.
enum _Way { sender, business, customer, check }

/// What a fact is called in the notice and where it is filled in; null for an answer that is no missing fact of such a sale.
({String text, _Way way})? _step(AppLocalizations l10n, GoodsAbroadAnswer fact) => switch (fact) {
  GoodsAbroadAnswer.sender => (text: l10n.goodsAbroadAskSender, way: _Way.sender),
  GoodsAbroadAnswer.fromPostalCode => (text: l10n.goodsAbroadAskFromPostalCode, way: _Way.business),
  GoodsAbroadAnswer.postalCode => (text: l10n.goodsAbroadAskPostalCode, way: _Way.customer),
  GoodsAbroadAnswer.buyerCapacity => (text: l10n.goodsAbroadAskBuyerCapacity, way: _Way.customer),
  GoodsAbroadAnswer.buyerVatId => (text: l10n.goodsAbroadAskBuyerVatId, way: _Way.customer),
  GoodsAbroadAnswer.vatIdHome => (text: l10n.goodsAbroadAskVatIdHome, way: _Way.customer),
  GoodsAbroadAnswer.vatIdCountry => (text: l10n.goodsAbroadAskVatIdCountry, way: _Way.customer),
  GoodsAbroadAnswer.vatIdInvalid => (text: l10n.goodsAbroadAskVatIdInvalid, way: _Way.customer),
  GoodsAbroadAnswer.vatCheck => (text: l10n.goodsAbroadAskVatCheck, way: _Way.check),
  GoodsAbroadAnswer.vatCheckNoAnswer => (text: l10n.goodsAbroadAskVatCheckNoAnswer, way: _Way.check),
  _ => null,
};

/// Why goods are refused and what can be done today; null for an answer that refuses nothing.
String? _refusedText(AppLocalizations l10n, GoodsAbroadAnswer answer) => switch (answer) {
  GoodsAbroadAnswer.customerAbroad => l10n.goodsAbroadCustomerAbroad,
  GoodsAbroadAnswer.deposit => l10n.goodsAbroadWhyDeposit,
  GoodsAbroadAnswer.territory => l10n.goodsAbroadWhyTerritory,
  GoodsAbroadAnswer.senderCustomer => l10n.goodsAbroadWhySenderCustomer,
  GoodsAbroadAnswer.private => l10n.goodsAbroadWhyPrivate,
  GoodsAbroadAnswer.thirdCountry => l10n.goodsAbroadWhyThirdCountry,
  _ => null,
};

/// What the answer [a] says of goods that are without VAT: for whom, and the number they are free with, an invented one while
/// [recording].
List<String> goodsFreeTexts(AppLocalizations l10n, GoodsAbroad a, {required bool recording}) => [
  for (final to in a.freeTo(GoodsAbroadAnswer.freeUnion)) l10n.goodsAbroadFreeUnion(localizedCountryName(l10n, to)),
  if (a.sale case (:final vatId, check: 'valid', sender: _)
      when vatId.isNotEmpty && a.freeTo(GoodsAbroadAnswer.freeUnion).isNotEmpty)
    l10n.goodsAbroadFreeNumber(shownVatId(vatId, recording: recording)),
  for (final to in a.freeTo(GoodsAbroadAnswer.freeExport)) l10n.goodsAbroadFreeExport(localizedCountryName(l10n, to)),
];

/// The missing facts of the goods of [document] and the refusals that a person can still change.
class GoodsAbroadSteps extends ConsumerWidget {
  const GoodsAbroadSteps({
    super.key,
    required this.document,
    required this.answer,
    required this.inForm,
    required this.onAnswered,
  });

  final GoodsDocument document;
  final GoodsAbroad answer;

  /// Whether the document is being written: the sender is then chosen in the form itself.
  final bool inForm;

  /// Called after a fact was filled in, for a page that has more to read again than the documents.
  final VoidCallback? onAnswered;

  /// Opens the place of a fact with [open], then reads the documents and what they are answered from again.
  Future<void> _fill(WidgetRef ref, BuildContext context, Future<void> Function() open) async {
    await open();
    // a page that was covered wakes in the next frame: what is refreshed before that would change it while it is built
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    await savedTo(ref, const ['customer_quotes', 'customer_orders', 'billing_customers', 'customer_vat_numbers', 'members']);
    onAnswered?.call();
  }

  /// Opens the record of the customer: its form, or with [numbers] its page, where the VAT numbers of other countries stand.
  Future<void> _customer(WidgetRef ref, BuildContext context, {required bool numbers}) async {
    final id = document.workspaceId;
    final all = await ref.read(billingCustomersWithOneTimeProvider(id).future);
    final record = all.where((c) => c.subjectId == document.subjectId).firstOrNull;
    if (record == null || !context.mounted) return;
    if (numbers && showsVatNumbersOf(record)) {
      await context.push<void>(Routes.moneyCustomer(document.subjectId));
      return;
    }
    await BillingCustomerFlow(ref, workspaceId: id).edit(context, existing: record);
  }

  /// Has the VAT number the goods are sold with checked, whichever of the customer's it is. A service that does not answer is an answer too: the notice then says it.
  Future<void> _check(WidgetRef ref, BuildContext context) async {
    await runGuarded(
      context,
      domain: 'money',
      message: 'vies check failed',
      errorText: context.l10n.viesCheckFailed,
      action: () => ref
          .read(customerVatNumberCommandsProvider)
          .check(document.workspaceId, document.subjectId, answer.sale?.vatId ?? ''),
    );
  }

  /// Opens the quote or the order to be changed.
  Future<void> _document(BuildContext context) => context.push<void>(
    document.isOrder ? Routes.moneyOrderEdit(document.id) : Routes.moneyQuoteEdit(document.id),
  );

  /// A button named [label] that opens a place, by the key [name].
  Widget _button(BuildContext context, WidgetRef ref, String name, String label, Future<void> Function() open) => TextButton(
    key: ValueKey('goods-abroad-do-$name'),
    onPressed: () => unawaited(_fill(ref, context, open)),
    child: Text(label),
  );

  /// Says who can fill in what the reader cannot, by the key [name].
  Widget _other(String name, String text) => Text(text, key: ValueKey('goods-abroad-other-$name'));

  /// The way to the customer's record: its form, or its page where the form does not hold what is missing: with [addresses] a
  /// saved address the document goes to, with [numbers] a VAT number of another country.
  Widget _toCustomer(
    BuildContext context,
    WidgetRef ref,
    String name, {
    bool addresses = false,
    bool numbers = false,
  }) {
    final l10n = context.l10n;
    if (answer.byPerson) return _other(name, l10n.goodsAbroadByPerson);
    if (!answer.addressMay) return _other(name, l10n.goodsAbroadByManager);
    final page = addresses && answer.lines.any((l) => l.addressId != null);
    return _button(
      context, ref, name, l10n.goodsAbroadDoCustomer, //
      () => page ? context.push<void>(Routes.moneyCustomer(document.subjectId)) : _customer(ref, context, numbers: numbers),
    );
  }

  /// The way to who sends the goods: the document, or the field of the form that stands above.
  Widget _toSender(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (inForm || document.id.isEmpty) return const SizedBox.shrink();
    if (!MoneyViewData.mayIssueInvoices(ref)) return _other('sender', l10n.goodsAbroadByIssuer);
    return _button(context, ref, 'sender', l10n.goodsAbroadDoSender, () => _document(context));
  }

  /// The way to the check of the VAT number; [again] after one without an answer.
  Widget _toCheck(BuildContext context, WidgetRef ref, {required bool again}) {
    final l10n = context.l10n;
    if (!MoneyViewData.mayIssueInvoices(ref)) return _other('check', l10n.goodsAbroadByIssuer);
    if (!MoneyViewData.gates(ref).supplierLookupOn) return _other('check', l10n.goodsAbroadCheckOff);
    return _button(
      context, ref, 'check', again ? l10n.goodsAbroadDoCheckAgain : l10n.goodsAbroadDoCheck, () => _check(ref, context), //
    );
  }

  /// The way to the business's own details.
  Widget _toBusiness(BuildContext context, WidgetRef ref) => MoneyViewData.mayChangeLegalIdentity(ref)
      ? _button(
          context, ref, 'business', context.l10n.goodsAbroadDoBusiness, () => context.push<void>(Routes.legalIdentity), //
        )
      : _other('business', context.l10n.goodsAbroadByOwner);

  /// The widget that fills in [fact].
  Widget _fillIn(BuildContext context, WidgetRef ref, GoodsAbroadAnswer fact, _Way way) => switch (way) {
    _Way.sender => _toSender(context, ref),
    _Way.business => _toBusiness(context, ref),
    _Way.customer => _toCustomer(
      context,
      ref,
      fact.word,
      addresses: fact == GoodsAbroadAnswer.postalCode,
      numbers: fact == GoodsAbroadAnswer.vatIdHome || fact == GoodsAbroadAnswer.vatIdCountry,
    ),
    _Way.check => _toCheck(context, ref, again: fact == GoodsAbroadAnswer.vatCheckNoAnswer),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final facts = {
      for (final line in answer.lines)
        if (!line.answer.refused) ...{if (line.missing.isEmpty) line.answer else ...line.missing},
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final reason in answer.reasons) ...[
          if (_refusedText(l10n, reason) case final text?) Text(text, key: ValueKey('goods-abroad-why-${reason.word}')),
          if (reason == GoodsAbroadAnswer.senderCustomer) _toSender(context, ref),
          if (reason == GoodsAbroadAnswer.private) _toCustomer(context, ref, reason.word),
        ],
        for (final fact in facts)
          if (_step(l10n, fact) case (:final text, :final way)?) ...[
            Text(text, key: ValueKey('goods-abroad-ask-${fact.word}')),
            _fillIn(context, ref, fact, way),
          ],
      ],
    );
  }
}
