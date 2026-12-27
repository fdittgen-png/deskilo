// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app reads of the server's two answers over all projects: whole, with a margin that is not known, and refused.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/l10n/project_time_labels.dart';
import 'package:deskilo/features/workspace/domain/bi_windowed_figure.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_projects.dart';
import 'package:deskilo/features/workspace/providers/bi_project_reader.dart';
import 'package:deskilo/features/workspace/providers/bi_windowed_reader.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'project_kpi_answers.dart';

void main() {
  test('the hours are read whole: in all, billed for, by project and by person', () {
    final k = projectHoursFromJson(projectHoursAnswer());
    expect((k.minutes, k.billableMinutes), (1590, 1440));
    expect([for (final p in k.projects) (p.projectId, p.title, p.minutes)], [
      ('p-shop', 'Shop relaunch', 990),
      ('p-logo', 'Logo', 600),
    ]);
    expect([for (final p in k.people) (p.memberId, p.external, p.minutes, p.billableMinutes)], [
      ('m-ada', false, 990, 960),
      (null, true, 360, 360),
      ('m-gone', false, 240, 120),
    ]);
    expect(projectHoursMeasure(k).value(KpiAggregation.sum), 1590);
  });

  test('no work at all is a known zero, a month that is not over is partial', () {
    expect(projectHoursMeasure(projectHoursFromJson(noProjectHoursAnswer())).quality, {KpiQuality.knownZero});
    final running = projectHoursMeasure(projectHoursFromJson(projectHoursAnswer(over: false)));
    expect(running.quality, {KpiQuality.partial});
    expect(running.reasons, ['period_not_over']);
  });

  test('the margin is read whole, in all and by project', () {
    final k = projectMarginFromJson(projectMarginAnswer());
    expect((k.salesMinor, k.costMinor, k.marginMinor, k.currency), (500000, 120000, 380000, 'EUR'));
    expect([for (final p in k.projects) (p.title, p.salesMinor, p.costMinor, p.marginMinor)], [
      ('Shop relaunch', 400000, 20000, 380000),
      ('Logo', 100000, 100000, 0),
    ]);
    expect(projectMarginMeasure(k).value(KpiAggregation.sum), 380000);
  });

  test('a margin the server does not name is unknown, never zero, and says how many costs are the reason', () {
    final k = projectMarginFromJson(projectMarginAnswer(withVat: true, other: 3));
    final m = projectMarginMeasure(k);
    expect(k.marginMinor, isNull);
    expect(m.unknown, isTrue);
    expect(m.value(KpiAggregation.sum), isNull);
    expect(m.quality, isNot(contains(KpiQuality.knownZero)));
    expect((k.costsWithVat, k.otherCurrency), (2, 3));
    expect(k.projects.last.marginMinor, isNull);
    expect((k.salesMinor, k.costMinor), (500000, 120000), reason: 'what is known stays known');
  });

  test('an amount that cannot travel exactly is unknown, not rounded', () {
    final k = projectMarginFromJson({...projectMarginAnswer(), 'margin_minor': '3800.5'});
    expect(k.marginMinor, isNull);
    expect(k.reasons, contains('amount_not_exact'));
    expect(k.quality, contains(KpiQuality.unavailable));
  });

  test('an answer without its lists or its sums is refused, not read as no work', () {
    for (final missing in ['projects', 'people', 'minutes']) {
      expect(
        () => projectHoursFromJson({...projectHoursAnswer()}..remove(missing)),
        throwsA(isA<JsonShapeException>()),
        reason: missing,
      );
    }
    expect(() => projectMarginFromJson({...projectMarginAnswer()}..remove('projects')), throwsA(isA<JsonShapeException>()));
    expect(() => projectHoursFromJson({...projectHoursAnswer(), 'minutes': -5}), throwsFormatException);
  });

  test('each figure is a function of its own, so that neither right stands for the other', () {
    final hours = BiWindowedFigure.ofModule(projectHoursKpiId)!, margin = BiWindowedFigure.ofModule(projectMarginKpiId)!;
    expect((hours.function, margin.function), ('kpi_project_hours', 'kpi_project_margin'));
    final read = hours.parse(projectHoursAnswer());
    expect(windowedMeasure(read, projectHoursKpiId, currency: 'EUR')!.numerator, 1590);
    final earned = margin.parse(projectMarginAnswer());
    expect(windowedMeasure(earned, projectMarginKpiId, currency: 'EUR')!.numerator, 380000);
  });

  test('a length of time reads in a cell as on the pages of the projects, in every language', () async {
    await initializeDateFormatting();
    for (final language in const ['en', 'de', 'fr', 'es', 'it']) {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      final format = AppFormat(locale: language, currencyCode: 'EUR');
      for (final minutes in const [0, 45, 60, 1590, 75000]) {
        expect(projectTimeCell(minutes, language), projectTimeText(l10n, format, minutes), reason: '$language $minutes');
      }
    }
    expect(projectTimeCell(-90, 'en'), '-1 h 30 min');
  });
}
