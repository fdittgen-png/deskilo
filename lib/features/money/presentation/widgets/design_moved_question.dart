// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question a person gets when somebody else saved the same document since the page showed it: look at the other
// version, take mine, take theirs. Closing it changes nothing and saves nothing.
import 'package:flutter/material.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/failure/saved_as_seen.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/address_window.dart';
import '../../domain/design_part.dart';
import '../../domain/report_kind.dart';
import '../report_kind_labels.dart';
import 'address_window_field.dart' show addressWindowLabel;
import 'report_editor_dialogs.dart' show reportLanguageName;

/// A part of the designs that somebody else changed, with what is stored of it now.
typedef MovedDesign = ({DesignPart part, MovedValue value});

/// Which version of a part stands.
enum DesignAnswer { mine, theirs }

/// Runs [save] and answers the parts somebody else changed since the page showed them, none when it was saved. Any other
/// failure is thrown on, and so is a refusal that names nothing this app knows.
Future<List<MovedDesign>> movedDesignsOf(Future<void> Function() save) async {
  try {
    await save();
    return const [];
  } on ValuesChangedMeanwhile catch (e, st) {
    final moved = [
      for (final value in e.values)
        if (DesignPart.fromId(value.column) case final part?) (part: part, value: value),
    ];
    if (moved.isEmpty) rethrow;
    TraceLogger.instance.warn('money', 'a design changed meanwhile', error: e, stackTrace: st);
    return moved;
  }
}

/// Asks which version of each of [moved] stands; null when the question was closed. [look] shows a document as it is
/// stored now.
Future<Map<DesignPart, DesignAnswer>?> askAboutMovedDesigns(
  BuildContext context,
  List<MovedDesign> moved, {
  required Future<void> Function(DesignPart part, Object? stored) look,
}) async {
  final l10n = context.l10n;
  final answers = <DesignPart, DesignAnswer>{};
  final submitted = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.movedValuesTitle,
      submitLabel: l10n.designMovedSubmit,
      submitKey: const ValueKey('design-moved-submit'),
      onSubmit: () async => answers.length < moved.length ? l10n.designMovedChoose : null,
      builder: (context, refresh) => [
        Text(l10n.designMovedIntro),
        for (final design in moved) ...[
          const FormGap.large(),
          _MovedDesignChoice(
            design: design,
            answer: answers[design.part],
            onLook: () => look(design.part, design.value.now),
            onAnswer: (answer) {
              answers[design.part] = answer;
              refresh();
            },
          ),
        ],
      ],
    ),
  );
  return submitted ? answers : null;
}

/// What [part] is called in a sentence: the document or the text, with its language where it has one.
String _partName(AppLocalizations l10n, DesignPart part) {
  final name = switch (part.sort) {
    DesignPartSort.document => reportKindLabel(l10n, reportKindById(part.name, reminderLevels: kMaxReminderLevels)!),
    DesignPartSort.text => l10n.designMovedText(part.name),
    DesignPartSort.addressWindow => l10n.addressWindowTitle,
  };
  return part.lang.isEmpty ? name : l10n.designMovedInLanguage(name, reportLanguageName(l10n, part.lang));
}

/// One part that moved: who changed it and when as far as that is known, the way to look at it, and the two answers.
class _MovedDesignChoice extends StatelessWidget {
  const _MovedDesignChoice({required this.design, required this.answer, required this.onLook, required this.onAnswer});

  final MovedDesign design;
  final DesignAnswer? answer;
  final VoidCallback onLook;
  final ValueChanged<DesignAnswer> onAnswer;

  /// Who changed it and when; a name is never guessed.
  String _changed(BuildContext context) {
    final format = appFormatOf(context);
    return switch ((design.value.changedAt, design.value.changedBy)) {
      (final at?, final by?) => context.l10n.movedValueBy(by, format.dateTime(at)),
      (final at?, null) => context.l10n.movedValueWhen(format.dateTime(at)),
      (null, _) => context.l10n.designMovedUnknown,
    };
  }

  /// The other version of a part that is no document, in words.
  String _said(AppLocalizations l10n) => switch (design.value.now) {
    final Object? place when design.part.sort == DesignPartSort.addressWindow =>
      addressWindowLabel(l10n, addressWindowFromWire(place is String ? place : null)),
    final String text when text.isNotEmpty => text,
    _ => l10n.movedValueNone,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = design.part.id;
    return Column(
      key: ValueKey('design-moved-$id'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_partName(l10n, design.part), style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        Text(_changed(context)),
        if (design.part.sort == DesignPartSort.document)
          TextButton.icon(
            key: ValueKey('design-moved-look-$id'),
            onPressed: onLook,
            icon: const Icon(Icons.visibility_outlined),
            label: Text(l10n.designMovedLook),
          )
        else ...[
          const FormGap.small(),
          Text(l10n.designMovedOther(_said(l10n))),
        ],
        const FormGap.small(),
        AppChoiceChips<DesignAnswer>(
          key: ValueKey('design-moved-answer-$id'),
          selected: answer,
          onSelected: onAnswer,
          choices: [
            AppChoice(value: DesignAnswer.mine, label: l10n.designMovedMine, key: ValueKey('design-moved-mine-$id')),
            AppChoice(value: DesignAnswer.theirs, label: l10n.designMovedTheirs, key: ValueKey('design-moved-theirs-$id')),
          ],
        ),
      ],
    );
  }
}
