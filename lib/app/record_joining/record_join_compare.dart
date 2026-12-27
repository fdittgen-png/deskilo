// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two records side by side before they are joined: each field where they differ, who stays, what happens then, and what
// speaks against it. On a narrow page the two stand one under the other, field by field.
import 'package:flutter/material.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/parties/record_joining.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import 'record_join_words.dart';

/// From this width on the two records stand beside each other: a label and two values of an address or a VAT number.
const _besideFrom = 560.0;

/// The comparison of [preview] while the record [stays] stays; [tags] names both records by their id.
class RecordJoinCompare extends StatelessWidget {
  const RecordJoinCompare({required this.preview, required this.tags, required this.stays, required this.onStays, super.key});

  final RecordJoinPreview preview;
  final Map<String, String> tags;
  final String stays;

  /// Told which record is to stay; null while nothing can be chosen.
  final ValueChanged<String>? onStays;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = Theme.of(context).textTheme.titleSmall;
    final way = preview.staying(stays);
    final goes = preview.going(stays);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(l10n.recordJoinIntro)),
            HelpDot(l10n.helpTopicTwoRecords, anchor: HelpAnchor.membersTwoRecords),
          ],
        ),
        const FormGap(),
        if (preview.differs.isEmpty)
          Text(l10n.recordJoinSame)
        else ...[
          Text(l10n.recordJoinDiffers, style: title),
          const FormGap.small(),
          LayoutBuilder(
            builder: (context, room) => _fields(
              context,
              beside: room.maxWidth >= _besideFrom, // content-fit: a label and two values need this much, wherever they are
            ),
          ),
        ],
        if (preview.notShown.isNotEmpty) ...[
          const FormGap.small(),
          Text(
            l10n.recordJoinNotShown([for (final field in preview.notShown) recordFieldLabel(l10n, field)].join(', ')),
            key: const ValueKey('record-join-not-shown'),
          ),
        ],
        const FormGap(),
        Text(l10n.recordJoinWhoStays, style: title),
        AppRadioRows<String>(
          selected: stays,
          onSelected: onStays,
          rows: [
            for (final id in [preview.one, preview.other])
              AppRadioRow(value: id, key: ValueKey('record-join-stays-$id'), title: Text(tags[id]!)),
          ],
        ),
        if (way.refused.isEmpty && preview.staying(goes).refused.isNotEmpty)
          Column(
            key: const ValueKey('record-join-not-this-way'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormGap.small(),
              Text(l10n.recordJoinRefused(tags[goes]!)),
              for (final text in recordJoinReasonTexts(l10n, preview.staying(goes).refused)) _point(Icons.info_outline, text),
            ],
          ),
        const FormGap(),
        if (way.refused.isEmpty) ...[
          Text(l10n.recordJoinWhatHappens, style: title),
          const FormGap.small(),
          for (final text in [
            recordJoinMovesText(l10n, way.effect.moves),
            ...recordJoinStayTexts(l10n, personalFormatOf(context), way),
            l10n.recordJoinAccessEnds(tags[goes]!),
          ])
            _point(Icons.arrow_right, text),
        ] else ...[
          Text(l10n.recordJoinRefused(tags[stays]!), style: title),
          const FormGap.small(),
          for (final text in recordJoinReasonTexts(l10n, way.refused))
            _point(Icons.block, text, color: Theme.of(context).colorScheme.error),
          if (preview.staying(goes).refused.isEmpty)
            Text(l10n.recordJoinOtherWay(tags[goes]!), key: const ValueKey('record-join-other-way')),
        ],
      ],
    );
  }

  /// The fields that differ, under the names of the two where they stand [beside] each other.
  Widget _fields(BuildContext context, {required bool beside}) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.labelLarge;
    Widget row(Widget label, Widget one, Widget other, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: label),
          const SizedBox(width: AppSpacing.sm),
          Expanded(flex: 6, child: one),
          const SizedBox(width: AppSpacing.sm),
          Expanded(flex: 6, child: other),
        ],
      ),
    );
    Widget under(String id, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(tags[id]!, style: Theme.of(context).textTheme.bodySmall), Text(value)],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (beside)
          row(const SizedBox.shrink(), Text(tags[preview.one]!, style: small), Text(tags[preview.other]!, style: small)),
        for (final MapEntry(key: field, :value) in preview.differs.entries)
          if ((recordFieldValue(l10n, field, value.one), recordFieldValue(l10n, field, value.other)) case (final one, final other))
            if (beside)
              row(Text(recordFieldLabel(l10n, field)), Text(one), Text(other), key: ValueKey('record-join-field-$field'))
            else
              Padding(
                key: ValueKey('record-join-field-$field'),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(recordFieldLabel(l10n, field), style: small),
                    under(preview.one, one),
                    under(preview.other, other),
                  ],
                ),
              ),
      ],
    );
  }

  /// One thing that happens or stands in the way.
  Widget _point(IconData icon, String text, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, color: color)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
