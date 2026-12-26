// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first line of the delivery sheet: the day of the delivery and the place its goods leave from. Untouched it says today
// and the usual place, and the delivery says neither to the server. Goods that lie in one other place leave from there, which
// is said and sent; when several others hold them, the person says which.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_facts.dart';

/// The key the problem of the day is reported under.
const deliveryDayField = 'goods-deliver-day';

/// The key the problem of the place is reported under.
const deliveryPlaceField = 'goods-deliver-place';

/// What the person said of the day and the place; null is what the server takes without a word.
class DeliveryWhenWhere {
  DateTime? day;
  String? _placeId;
  bool _open = false;
  DateInputProblem? _problem;

  /// The words of a day that cannot be sent, null when there is none.
  String? problem(AppLocalizations l10n) => _problem == null ? null : dateInputProblemText(l10n, _problem!);

  /// The place to send for [lineIds]: the one chosen, else the only one that holds them when it is not the usual one.
  DeliveryPlace? placeFor(DeliveryFacts facts, Iterable<String> lineIds) => facts.placeFor(lineIds, _placeId);

  /// The words of a place that is still to be said, null when none is.
  String? placeProblem(AppLocalizations l10n, DeliveryFacts facts, Iterable<String> lineIds) =>
      facts.mustChoose(lineIds) && placeFor(facts, lineIds) == null ? l10n.goodsDeliverPlaceMissing : null;

  /// The button that opens the fields; it names the place only where there are [several] to choose from.
  Widget _changeButton(AppLocalizations l10n, VoidCallback refresh, {required bool several}) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      key: const ValueKey('goods-deliver-change'),
      onPressed: () {
        _open = true;
        refresh();
      },
      child: Text(several ? l10n.goodsDeliverChange : l10n.goodsDeliverChangeDay),
    ),
  );

  /// The sentence, and once asked for the fields: the day from the server's first to its today, and the place among those
  /// that hold [lineIds]. They stand open at once when the place has to be said. [usual] names the place without a choice,
  /// null while it is not known.
  List<Widget> fields(
    BuildContext context, {
    required DeliveryFacts facts,
    required Iterable<String> lineIds,
    required String? usual,
    required VoidCallback refresh,
    required ValueChanged<DeliveryPlace> onPlace,
  }) {
    final l10n = context.l10n;
    final choices = facts.choicesFor(lineIds);
    final place = placeFor(facts, lineIds);
    final asks = facts.mustChoose(lineIds);
    // the usual place is not said for goods that do not lie there
    final from = place?.title ?? (asks ? null : usual);
    final said = day == null ? null : appFormatOf(context).dates(DateShape.date).format(day!);
    return [
      Text(switch ((said, from)) {
        (null, null) => l10n.goodsDeliverToday,
        (null, final from?) => l10n.goodsDeliverTodayFrom(from),
        (final said?, null) => said,
        (final said?, final from?) => l10n.goodsDeliverOnFrom(said, from),
      }, key: const ValueKey('goods-deliver-when-where')),
      if (facts.today case final today?)
        if (!_open && !asks)
          _changeButton(l10n, refresh, several: choices.length > 1)
        else ...[
          const FormGap(),
          AppDateField(
            key: const ValueKey('goods-deliver-day'),
            label: l10n.goodsDeliverDayField,
            fieldKey: deliveryDayField,
            value: day ?? today,
            first: facts.since,
            last: today,
            showProblem: true,
            onChanged: (read) {
              _problem = read.problem;
              // today said is today unsaid: the call stays the one of an untouched sheet
              if (read.date case final date?) day = date == today ? null : date;
              refresh();
            },
          ),
          if (choices.isNotEmpty) ...[
            const FormGap(),
            AppDropdownField<String>(
              key: const ValueKey('goods-deliver-place'),
              fieldKey: deliveryPlaceField,
              label: l10n.goodsDeliverPlaceField,
              value: place?.id ?? choices.where((p) => p.id == facts.salePlace?.id).firstOrNull?.id,
              items: [for (final p in choices) (p.id, p.title)],
              onChanged: (id) {
                if (choices.where((p) => p.id == id).firstOrNull case final chosen?) {
                  _placeId = chosen.id;
                  // a place said does not close the fields it was said in
                  _open = true;
                  onPlace(chosen);
                }
              },
            ),
          ],
        ],
    ];
  }
}
