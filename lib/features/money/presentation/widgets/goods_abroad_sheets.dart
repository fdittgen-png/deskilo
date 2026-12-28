// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two answers a person gives about goods that cross a border: the country a record lacks, and that the home VAT is
// right. A refusal is said in the sheet, and what was typed stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/data/app_failure_from.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/goods_abroad.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/goods_abroad_providers.dart';
import 'goods_abroad_notice.dart' show goodsSenderLabel;

/// Why an answer about goods abroad was not taken, from the [code] and the [detail] the server names.
@visibleForTesting
String goodsAbroadProblemText(AppLocalizations l10n, String? code, String? detail) => switch ((code, detail)) {
  (DkCode.dkq24, 'sender') => l10n.goodsAbroadProblemSender,
  (DkCode.dkq24, 'reason') => l10n.goodsAbroadProblemReason,
  (DkCode.dkq24, 'way') => l10n.goodsAbroadProblemWay,
  (DkCode.dkq24, 'country') => l10n.goodsAbroadProblemCountry,
  (DkCode.dkq24, 'append_only') => l10n.goodsAbroadProblemKept,
  (DkCode.dkq24, 'own_profile') => l10n.goodsAbroadPersonAdds,
  (DkCode.dkn01, _) => l10n.goodsAbroadProblemRight,
  _ => l10n.goodsAbroadProblemOther,
};

/// Asks for the country the customer of [document] lacks, or its saved address [addressId].
Future<bool> showGoodsCountrySheet(BuildContext context, GoodsDocument document, {String? addressId}) {
  final l10n = context.l10n;
  final country = TextEditingController();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsAbroadGiveCountry,
      submitLabel: l10n.goodsAbroadGiveCountry,
      submitKey: const ValueKey('goods-abroad-country-submit'),
      onDispose: country.dispose,
      onSubmit: () => _send(
        ref,
        l10n,
        document,
        () => ref.read(goodsAbroadRepositoryProvider).giveCountry(document, country.text, addressId: addressId),
      ),
      builder: (context, refresh) => [
        Text(addressId == null ? l10n.goodsAbroadAskCustomerCountry : l10n.goodsAbroadAskAddressCountry),
        const FormGap(),
        CountryField(controller: country, fieldKey: 'goods-abroad-country', list: CountryList.postal),
      ],
    ),
  );
}

/// Asks who sends the goods of [document] that go [from] one country [to] another, and why the home VAT is right. Nothing is
/// chosen beforehand.
Future<bool> showGoodsHomeVatSheet(
  BuildContext context,
  GoodsDocument document, {
  required String from,
  required String to,
}) {
  final l10n = context.l10n;
  final reason = TextEditingController();
  GoodsSender? sender;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsAbroadSayHomeVat,
      submitLabel: l10n.goodsAbroadSayHomeVat,
      submitKey: const ValueKey('goods-abroad-home-vat-submit'),
      onDispose: reason.dispose,
      onSubmit: () => _send(
        ref,
        l10n,
        document,
        () => ref
            .read(goodsAbroadRepositoryProvider)
            .sayHomeVat(document, from: from, to: to, sender: sender, reason: reason.text.trim()),
      ),
      builder: (context, refresh) => [
        Text(
          l10n.goodsAbroadConfirming(localizedCountryName(l10n, from), localizedCountryName(l10n, to)),
          key: const ValueKey('goods-abroad-confirming'),
        ),
        const FormGap(),
        AppDropdownField<GoodsSender>(
          key: const ValueKey('goods-abroad-sender'),
          label: l10n.goodsAbroadSenderField,
          value: sender,
          items: [for (final s in GoodsSender.values) (s, goodsSenderLabel(l10n, s))],
          onChanged: (s) {
            sender = s;
            refresh();
          },
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('goods-abroad-reason'),
          controller: reason,
          label: l10n.goodsAbroadReasonField,
        ),
      ],
    ),
  );
}

/// Runs [action] and reads the document again; null when it was taken, else what to tell the person.
Future<String?> _send(WidgetRef ref, AppLocalizations l10n, GoodsDocument document, Future<void> Function() action) async {
  final outcome = await runCommand(action, what: 'an answer about goods abroad');
  switch (outcome) {
    case CommandDone():
      if (document.isOrder) {
        ref.invalidate(customerOrderProvider((workspaceId: document.workspaceId, orderId: document.id)));
      } else {
        ref.invalidate(customerQuoteProvider((workspaceId: document.workspaceId, quoteId: document.id)));
      }
      return null;
    case CommandRefused(refusal: Refusal(:final code, :final details)):
      return goodsAbroadProblemText(l10n, code, details);
    default:
      return l10n.goodsAbroadProblemOther;
  }
}
