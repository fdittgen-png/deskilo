// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote, an order or an invoice being written says about its goods that cross a border: whether they can be invoiced, what is missing, and the
// button that supplies it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/goods_abroad.dart';
import '../quotes/quote_text.dart' show quoteDate;
import '../screens/money_view_data.dart' show MoneyViewData;
import 'customer_vat_numbers_section.dart' show shownVatId;
import 'goods_abroad_sheets.dart';
import 'goods_abroad_steps.dart';

/// Who sends the goods, in words; empty for a sender this app does not know.
String goodsSenderLabel(AppLocalizations l10n, GoodsSender? sender) => switch (sender) {
  GoodsSender.business => l10n.goodsAbroadSenderBusiness,
  GoodsSender.customer => l10n.goodsAbroadSenderCustomer,
  GoodsSender.carrierBusiness => l10n.goodsAbroadSenderCarrierBusiness,
  GoodsSender.carrierCustomer => l10n.goodsAbroadSenderCarrierCustomer,
  null => '',
};

/// What [said] says in one line: who confirmed the home VAT of a way, when, who sends the goods and why.
String goodsHomeVatSaidText(BuildContext context, GoodsHomeVatSaid said) {
  final l10n = context.l10n;
  return l10n.goodsAbroadSaid(
    localizedCountryName(l10n, said.from),
    localizedCountryName(l10n, said.to),
    said.by.isEmpty ? '–' : said.by,
    switch (said.on) { final day? => quoteDate(context, day), null => '–' },
    goodsSenderLabel(l10n, said.sender),
    said.reason,
  );
}

/// The notice of one document; nothing while every line is at home and nobody said anything.
class GoodsAbroadNotice extends ConsumerWidget {
  const GoodsAbroadNotice({super.key, required this.document, required this.answer, this.onAnswered, this.inForm = false, this.orderCan = false, this.soldWith = ''});

  /// Whether this is an invoice written free, which knows no way of its goods, and an order can invoice what it cannot.
  final bool orderCan;

  final GoodsDocument document;

  /// Whether the document is being written. Its home VAT is then not confirmed here: the server records that for the
  /// document as it was saved.
  final bool inForm;

  /// Called after an answer was taken, for a page that has more to read again than the documents.
  final VoidCallback? onAnswered;

  /// Opens the sheet of an answer and says when it was taken.
  Future<void> _ask(Future<bool> Function() sheet) async {
    if (await sheet()) onAnswered?.call();
  }

  /// What the server answers; null for a document without goods.
  final GoodsAbroad? answer;

  /// The customer's VAT number the form leads to, while no server answered with one; '' for none.
  final String soldWith;

  /// The VAT number the goods of [a] are sold with; null without one, where the sentence of its valid check names it already, and
  /// for goods that are not sold at all.
  String? _unnamedVatId(GoodsAbroad a) {
    final vatId = a.sale?.vatId ?? soldWith;
    final named = a.sale?.check == 'valid' && a.freeTo(GoodsAbroadAnswer.freeUnion).isNotEmpty;
    return vatId.isEmpty || a.refused || named ? null : vatId;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = answer;
    if (a == null || (a.ok && a.said.isEmpty && !a.lines.any((l) => l.answer != GoodsAbroadAnswer.ok))) return const SizedBox.shrink();
    final l10n = context.l10n;
    final mayIssue = MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices');
    final recording = ref.watch(recordingPrivacyProvider);
    final free = goodsFreeTexts(l10n, a, recording: recording);
    // while the form alone speaks nothing is known to be missing: what stands at the top is that saving tells
    final later = a.lines.every((l) => l.answer == GoodsAbroadAnswer.afterSaving);
    return Padding(
      key: const ValueKey('goods-abroad'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(a.ok ? Icons.check_circle_outline : later ? Icons.info_outline : Icons.warning_amber_outlined),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  a.ok
                      ? l10n.goodsAbroadTitleOk
                      : later
                      ? l10n.goodsAbroadWhenSaved
                      : a.refused
                      ? l10n.goodsAbroadTitleRefused
                      : l10n.goodsAbroadTitleOpen,
                  key: ValueKey(later ? 'goods-abroad-when-saved' : 'goods-abroad-title'),
                ),
              ),
            ],
          ),
          for (final text in free) Text(text, key: ValueKey('goods-abroad-free-$text')),
          if (_unnamedVatId(a) case final vatId?)
            Text(
              l10n.goodsAbroadSoldWith(shownVatId(vatId, recording: recording)),
              key: const ValueKey('goods-abroad-sold-with'),
            ),
          if (a.has(GoodsAbroadAnswer.afterSaving) && !later)
            Text(l10n.goodsAbroadWhenSaved, key: const ValueKey('goods-abroad-when-saved')),
          GoodsAbroadSteps(document: document, answer: a, inForm: inForm, onAnswered: onAnswered),
          if (orderCan && a.has(GoodsAbroadAnswer.customerAbroad))
            Text(l10n.goodsAbroadOrderCan, key: const ValueKey('goods-abroad-order-can')),
          if (a.has(GoodsAbroadAnswer.customerCountry)) ..._customerCountry(context, a, mayIssue: mayIssue),
          for (final id in a.addressesOpen) ..._addressCountry(context, a, id, mayIssue: mayIssue),
          for (final way in a.waysOpen) ..._homeVat(context, way, mayIssue: mayIssue),
          for (final said in a.said)
            Text(goodsHomeVatSaidText(context, said), key: ValueKey('goods-abroad-said-${said.from}-${said.to}')),
        ],
      ),
    );
  }

  /// The customer has no country: the button, or who can add it.
  List<Widget> _customerCountry(BuildContext context, GoodsAbroad a, {required bool mayIssue}) {
    final l10n = context.l10n;
    return [
      Text(l10n.goodsAbroadAskCustomerCountry),
      if (a.byPerson)
        Text(l10n.goodsAbroadPersonAdds, key: const ValueKey('goods-abroad-person-adds'))
      else if (mayIssue && a.countryMay)
        TextButton(
          key: const ValueKey('goods-abroad-customer-country'),
          onPressed: () => _ask(() => showGoodsCountrySheet(context, document)),
          child: Text(l10n.goodsAbroadGiveCountry),
        )
      else
        Text(l10n.goodsAbroadManagerAdds, key: const ValueKey('goods-abroad-manager-adds')),
    ];
  }

  /// The saved address [id] has no country; an own address without one is the customer's, asked for above.
  List<Widget> _addressCountry(BuildContext context, GoodsAbroad a, String? id, {required bool mayIssue}) {
    final l10n = context.l10n;
    return [
      Text(l10n.goodsAbroadAskAddressCountry),
      if (mayIssue && a.addressMay && id != null)
        TextButton(
          key: ValueKey('goods-abroad-address-country-$id'),
          onPressed: () => _ask(() => showGoodsCountrySheet(context, document, addressId: id)),
          child: Text(l10n.goodsAbroadGiveCountry),
        )
      else
        Text(l10n.goodsAbroadManagerAdds),
    ];
  }

  /// Goods of a customer at home go the [way], and nobody confirmed the home VAT.
  List<Widget> _homeVat(BuildContext context, ({String from, String to}) way, {required bool mayIssue}) {
    final l10n = context.l10n;
    return [
      Text(l10n.goodsAbroadAskHomeVat(localizedCountryName(l10n, way.from), localizedCountryName(l10n, way.to))),
      if (inForm)
        Text(l10n.goodsAbroadAfterSaving, key: const ValueKey('goods-abroad-after-saving'))
      else if (mayIssue)
        TextButton(
          key: ValueKey('goods-abroad-home-vat-${way.from}-${way.to}'),
          onPressed: () => _ask(() => showGoodsHomeVatSheet(context, document, from: way.from, to: way.to, term: answer?.term)),
          child: Text(l10n.goodsAbroadSayHomeVat),
        ),
    ];
  }
}
