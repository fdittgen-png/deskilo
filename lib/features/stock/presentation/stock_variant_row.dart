// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One combination of sizes and colours as it is typed in the form for goods: whether it is wanted, its price and its code.
import 'package:flutter/widgets.dart';

import '../../../core/format/amount_input.dart';
import '../../../core/i18n/app_format.dart';
import '../domain/stock_config.dart';
import '../domain/stock_variants.dart';

/// One line of the list of combinations. What is typed in it stays while the form is open, also when it is not ticked.
class VariantRow {
  /// A combination of [values]; [stored] is the variant it is already.
  VariantRow({required this.format, required this.values, required this.active, this.stored})
    : price = TextEditingController(
        text: stored?.priceCents == null ? '' : amountInputText(stored!.priceCents!, currency: format.currencyCode, locale: format.locale),
      ),
      further = [...?stored?.codes?.skip(1)],
      code = TextEditingController(text: stored?.codes?.firstOrNull?.code ?? '');

  /// The member's format and the business's currency: what the price is typed and read in.
  final AppFormat format;

  /// The variant as it is stored; null for a combination that is not one yet.
  final StockVariant? stored;

  /// Dimension id to value id.
  final Map<String, String> values;
  final TextEditingController price;
  final TextEditingController code;

  /// The codes the variant has beside the one in the line, as one for its pack: they are kept until they are removed.
  final List<StockCodeDraft> further;

  /// Whether the combination is ticked.
  bool active;

  /// The id of the stored variant; null for a new one.
  String? get id => stored?.id;

  AmountRead get _read =>
      readAmountInput(price.text, locale: format.locale, currency: format.currencyCode, allowNegative: false);

  /// The price in minor units, or null when none is typed (or what is typed is no amount, said under the field).
  int? get priceCents => _read.minor;

  /// Why the typed price is no amount; null for one that is, and for none.
  AmountInputProblem? get priceProblem => _read.problem;

  /// The code as it is typed; empty for none.
  String get codeText => code.text.trim();

  /// All codes of the variant. One left alone keeps its kind and its unit, one typed by hand is the business's own.
  List<StockCodeDraft> get codes {
    final held = stored?.codes?.firstOrNull;
    return [
      if (codeText.isNotEmpty)
        if (held != null && held.code == codeText) held else StockCodeDraft(code: codeText, kind: 'own', unit: held?.unit),
      ...further,
    ];
  }

  /// The line as a save sends it. The codes of a stored variant that were never read are not sent: they stay as they are.
  StockVariant get variant => StockVariant(
    id: id,
    values: values,
    priceCents: priceCents,
    active: active,
    label: stored?.label ?? '',
    codes: stored != null && stored!.codes == null && codeText.isEmpty ? null : codes,
  );

  /// Lets go of the two fields.
  void dispose() {
    price.dispose();
    code.dispose();
  }
}
