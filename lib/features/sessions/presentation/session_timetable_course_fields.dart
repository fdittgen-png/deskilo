// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The course part of a timetable entry's sheet: the title, how many sessions, and a price of its own, with what is wrong
// with each before saving and what the server refused, beside its field.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/format/amount_input.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../application/session_timetable_commands.dart';
import '../domain/timetable_course.dart';

const _title = 'courseTitle',
    _occurrences = 'courseOccurrences',
    _price = 'coursePrice';

/// The course as the sheet holds it while it is open: whether the service chosen is offered as one, and its three fields.
class TimetableCourseDraft {
  TimetableCourseDraft({required this.currency, required this.locale});

  /// For a sheet opened from [context]: the currency of the business and the way its reader writes amounts.
  factory TimetableCourseDraft.on(BuildContext context, WidgetRef ref) {
    final format = appFormatOf(context);
    return TimetableCourseDraft(
      currency:
          ref.read(currentWorkspaceProvider).value?.currencyCode ??
          format.currencyCode,
      locale: format.locale,
    );
  }

  /// The currency of the business, which a price of the course is written in.
  final String currency;
  final String locale;

  /// The entry gives a course: its fields are shown, checked and sent.
  bool given = false;

  /// What the service chosen costs, which a course without a price of its own costs too.
  int servicePriceMinor = 0;

  /// The texts the fields start with: those of [held], or empty.
  Map<String, String> texts(TimetableCourse? held) => {
    _title: held?.title ?? '',
    _occurrences: held == null ? '' : '${held.occurrences}',
    _price: switch (held?.priceMinor) {
      final minor? => amountInputText(
        minor,
        currency: currency,
        locale: locale,
      ),
      null => '',
    },
  };

  AmountRead _priceRead(FormControllers fields) => readAmountInput(
    fields.text(_price),
    locale: locale,
    currency: currency,
    allowNegative: false,
  );

  /// The course as it is written; null for a class.
  TimetableCourse? build(FormControllers fields) => given
      ? TimetableCourse(
          title: fields.text(_title).trim(),
          occurrences: int.tryParse(fields.text(_occurrences)) ?? 0,
          priceMinor: _priceRead(fields).minor,
        )
      : null;

  /// What is wrong with it before saving, by field.
  FieldErrors problems(FormControllers fields, AppLocalizations l10n) {
    final problems = build(fields)?.problems;
    if (problems == null) return const {};
    return {
      if (problems.contains(TimetableCourseProblem.titleMissing))
        _title: l10n.courseFormTitleMissing
      else if (problems.contains(TimetableCourseProblem.titleTooLong))
        _title: l10n.refusalCourseTitle(TimetableCourseLimits.maxTitle),
      if (problems.contains(TimetableCourseProblem.occurrencesOutOfRange))
        _occurrences: _occurrencesText(l10n),
      if (_priceRead(fields).problem case final p?)
        _price: amountInputProblemText(l10n, p, currency: currency),
    };
  }

  /// The words of [refusal] by the field it is about; empty for one that is about no field of a course.
  static FieldErrors refused(
    TimetableRefusal? refusal,
    AppLocalizations l10n,
  ) => switch ((refusal?.code, TimetableCourseRule.of(refusal?.details))) {
    (DkCode.dko01, TimetableCourseRule.title) => {
      _title: l10n.refusalCourseTitle(TimetableCourseLimits.maxTitle),
    },
    (DkCode.dko01, TimetableCourseRule.occurrences) => {
      _occurrences: _occurrencesText(l10n),
    },
    // the hint of this refusal is the number of sessions held or booked, not a day
    (DkCode.dko01, TimetableCourseRule.occurrencesHeld) => {
      _occurrences: switch (int.tryParse(refusal?.day ?? '')) {
        final count? => l10n.refusalCourseHeldCount(count),
        null => l10n.refusalCourseHeld,
      },
    },
    (DkCode.dko01, TimetableCourseRule.price) => {
      _price: l10n.refusalCoursePrice,
    },
    _ => const {},
  };
}

/// How many sessions a course may have, in words.
String _occurrencesText(AppLocalizations l10n) => l10n.refusalCourseOccurrences(
  TimetableCourseLimits.minOccurrences,
  TimetableCourseLimits.maxOccurrences,
);

/// The three fields of a course: its title, how many sessions, and its own price, whose helper names the price of the
/// service that an empty one stands for. Each has the help symbol of the guide's section on courses.
class TimetableCourseFields extends StatelessWidget {
  const TimetableCourseFields({
    super.key,
    required this.draft,
    required this.fields,
  });

  final TimetableCourseDraft draft;
  final FormControllers fields;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppTextField(
          key: const ValueKey('session-timetable-course-title'),
          controller: fields[_title],
          fieldKey: _title,
          label: l10n.courseFormTitle,
          maxLength: TimetableCourseLimits.maxTitle,
          textCapitalization: TextCapitalization.sentences,
          help: HelpDot(l10n.courseFormTitle, anchor: HelpAnchor.sessionTimetableCourse),
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('session-timetable-course-occurrences'),
          controller: fields[_occurrences],
          fieldKey: _occurrences,
          label: l10n.courseFormOccurrences,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          help: HelpDot(l10n.courseFormOccurrences, anchor: HelpAnchor.sessionTimetableCourse),
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('session-timetable-course-price'),
          controller: fields[_price],
          fieldKey: _price,
          label: l10n.courseFormPrice,
          helper: draft.servicePriceMinor == 0
              ? l10n.courseFormPriceFree
              : l10n.courseFormPriceHelper(
                  appFormatOf(context)
                      .money(draft.servicePriceMinor, currency: draft.currency),
                ),
          currency: draft.currency,
          allowNegative: false,
          help: HelpDot(l10n.courseFormPrice, anchor: HelpAnchor.sessionTimetableCourse),
        ),
      ],
    );
  }
}
