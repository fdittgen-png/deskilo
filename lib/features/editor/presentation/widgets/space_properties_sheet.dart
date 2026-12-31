// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import 'whole_place_off_notice.dart';

/// What the properties sheet hands back when saved.
typedef SpaceProperties = ({String name, bool bookable, int priceCents});

/// #1154 — ONE properties sheet for a whole-bookable space. The office
/// sheet (0057) and the desk sheet (0059) were the same sixty lines with
/// two words swapped; a field added to one was forgotten on the other.
/// Returns null when dismissed without saving. [keyPrefix] keeps the
/// two surfaces' widget keys distinct (`office-price-field`,
/// `desk-bookable-switch`…).
Future<SpaceProperties?> showSpacePropertiesSheet(
  BuildContext context, {
  required String title,
  required String nameLabel,
  required String name,
  required bool bookable,
  required int priceCents,
  required String keyPrefix,
}) async {
  final format = appFormatOf(context); // #3484 — read before the await
  final l10n = context.l10n;
  var isBookable = bookable;
  final nameField = TextEditingController(text: name);
  // Price per half-day — the 0050 level shape.
  final price = TextEditingController(
    text: priceCents == 0 ? '' : centsToMajor(priceCents),
  );
  final saved = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (context) => SingleChildScrollView(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: StatefulBuilder(
        builder: (context, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: ValueKey('$keyPrefix-name-field'),
              controller: nameField,
              label: nameLabel,
            ),
            AppSwitchRow(
              key: ValueKey('$keyPrefix-bookable-switch'),
              title: l10n.editorBookableAsWhole,
              // #1216 — say what the switch DOES. "Bookable as a whole"
              // is the app's word for it; whether somebody can take the
              // room and everything in it is the question being asked.
              subtitle: l10n.editorBookableAsWholeHint,
              value: isBookable,
              onChanged: (v) => setSheetState(() => isBookable = v),
            ),
            WholePlaceOffNotice(bookable: isBookable),
            _PriceWhileBookable(bookable: isBookable, price: price, keyPrefix: keyPrefix),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: ValueKey('space-properties-sheet-save-$keyPrefix'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    ),
  );
  if (saved != true) return null;
  return (
    name: nameField.text.trim().isEmpty ? name : nameField.text.trim(),
    bookable: isBookable,
    priceCents: format.parseMinor(price.text) ?? 0,
  );
}

/// The price of a place that can be booked as a whole. A price means nothing for any other place, so the field arrives
/// with the switch: greyed and inert it would read as broken.
class _PriceWhileBookable extends StatelessWidget {
  const _PriceWhileBookable({required this.bookable, required this.price, required this.keyPrefix});

  final bool bookable;
  final TextEditingController price;

  /// Keeps the field's key apart between a room and a desk.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    alignment: Alignment.topCenter,
    child: bookable
        ? Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: AppTextField(
              key: ValueKey('$keyPrefix-price-field'),
              controller: price,
              label: context.l10n.levelPriceLabel,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          )
        : const SizedBox(width: double.infinity),
  );
}
