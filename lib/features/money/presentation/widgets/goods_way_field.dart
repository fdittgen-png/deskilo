// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who sends goods that cross a border, on the form of a quote or an order, and where goods go that the customer collects.
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/delivery_term.dart';
import '../../domain/document_handover.dart';
import '../../domain/goods_abroad.dart';
import 'goods_abroad_notice.dart' show goodsSenderLabel;

/// The choice of the sender and, for goods the customer collects, the country they go to.
class GoodsWayField extends StatefulWidget {
  const GoodsWayField({
    super.key,
    required this.handover,
    required this.collected,
    required this.home,
    required this.onChanged,
  });

  final DocumentHandover handover;

  /// Whether the customer collects the goods: only then the document has to say where they go.
  final bool collected;

  /// The country the goods leave, where they count as staying while nothing is said.
  final String home;

  /// Takes the document's handover as changed; null locks the choices.
  final ValueChanged<DocumentHandover>? onChanged;

  @override
  State<GoodsWayField> createState() => _GoodsWayFieldState();
}

class _GoodsWayFieldState extends State<GoodsWayField> {
  late final _to = TextEditingController(text: widget.handover.collectedTo);

  @override
  void initState() {
    super.initState();
    _to.addListener(_taken);
  }

  @override
  void didUpdateWidget(GoodsWayField old) {
    super.didUpdateWidget(old);
    // a document read again replaces what was chosen; what was chosen here is there already
    final to = widget.handover.collectedTo;
    if (to != old.handover.collectedTo && to != _to.text) _to.text = to;
  }

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  /// Hands on the country chosen.
  void _taken() {
    final code = _to.text.trim().toUpperCase();
    if (code != widget.handover.collectedTo) widget.onChanged?.call(widget.handover.withCollectedTo(code));
  }

  /// What stands under the sender: where it was taken from, or that the delivery term leaves two of them.
  String? _helper(AppLocalizations l10n) {
    final term = widget.handover.term;
    if (term == null || widget.handover.chosenSender != null) return null;
    return term.sender == null
        ? DeliveryTermCode.of(term.code) == null ? null : l10n.goodsAbroadSenderTermOpen(term.text)
        : l10n.goodsAbroadWayFromTerm(term.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final handover = widget.handover;
    final change = widget.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppDropdownField<GoodsSender>(
          key: const ValueKey('goods-way-sender'),
          label: l10n.goodsAbroadSenderField,
          help: HelpDot(l10n.goodsAbroadSenderField, anchor: MoneyHelpAnchor.moneyGoodsAbroad),
          value: handover.chosenSender ?? handover.term?.sender,
          items: [for (final s in GoodsSender.values) (s, goodsSenderLabel(l10n, s))],
          itemKey: (s) => ValueKey('goods-way-sender-${s.name}'),
          helper: _helper(l10n),
          error: handover.senderAgainstTerm ? l10n.goodsAbroadWayNotTerm(handover.term!.text) : null,
          onChanged: change == null ? null : (s) => change(handover.withSender(s)),
        ),
        if (widget.collected) ...[
          const FormGap(),
          Text(l10n.goodsAbroadWayTo),
          CountryField(
            controller: _to,
            textKey: const ValueKey('goods-way-to'),
            list: CountryList.postal,
            helper: l10n.goodsAbroadWayToHint(localizedCountryName(l10n, widget.home)),
            enabled: change != null,
          ),
        ],
      ],
    );
  }
}
