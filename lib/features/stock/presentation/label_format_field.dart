// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 -- the label format as a person chooses it: a picker of the formats (not set, or one of them), each named with
// where it prints, and under it the text a format held before the upgrade cleared it, to choose again.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/label_formats.dart';

/// The name of [format] as the app says it.
String labelFormatName(AppLocalizations l10n, LabelFormat format) => switch (format.id) {
  'shelf_a4_2x7' => l10n.printLabelsFormatShelf2x7,
  'shelf_a4_3x8' => l10n.printLabelsFormatShelf3x8,
  'tag_58' => l10n.printLabelsFormatTag58,
  'tag_80' => l10n.printLabelsFormatTag80,
  _ => format.id,
};

/// Where [format] prints.
String _labelFormatMedium(AppLocalizations l10n, LabelFormat format) => switch (format.medium) {
  LabelMedium.a4Sheet => l10n.printLabelsMediumSheet,
  LabelMedium.thermalRoll => l10n.printLabelsMediumRoll,
};

/// One line for [format]: its name and where it prints.
String _labelFormatLine(AppLocalizations l10n, LabelFormat format) => l10n.labelWithValue(labelFormatName(l10n, format), _labelFormatMedium(l10n, format));

/// The stored [id] as a person reads it: the format's name, or the id itself when no format has it.
String labelFormatText(AppLocalizations l10n, Object? id) {
  final format = labelFormatOf(id as String?);
  return format == null ? id?.toString() ?? '' : labelFormatName(l10n, format);
}

/// The picker of a label format: none, or one of [formats] (all of them by default).
class LabelFormatField extends StatelessWidget {
  const LabelFormatField({
    super.key,
    required this.fieldKey,
    required this.value,
    required this.onChanged,
    this.lost,
    this.formats = labelFormats,
    this.allowNone = true,
    this.label,
  });

  final Key fieldKey;
  final String? value;
  final ValueChanged<String?> onChanged;

  /// The text a cleared format held; shown as a format to choose again.
  final String? lost;
  final List<LabelFormat> formats;
  final bool allowNone;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = formats.any((f) => f.id == value) ? value : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDropdownField<String?>(
          key: fieldKey,
          label: label ?? l10n.itemGroupLabelTemplate,
          value: shown,
          items: [if (allowNone) (null, l10n.itemGroupNotSet), for (final f in formats) (f.id, _labelFormatLine(l10n, f))],
          onChanged: onChanged,
        ),
        if (lost != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              l10n.printLabelsChooseAgain(lost!),
              key: const ValueKey('label-format-lost'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
