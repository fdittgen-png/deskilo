// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A price with the VAT in it, without a form: what is asked of the server and read from it, and that every sum before VAT
// takes the amount the server says, or none where it said none.
import 'dart:convert';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_draft.dart';
import 'package:deskilo/features/projects/domain/project_invoice_choice.dart';
import 'package:deskilo/features/projects/domain/project_work_columns.dart';
import 'package:deskilo/features/projects/domain/project_work_csv.dart';
import 'package:deskilo/features/projects/domain/project_work_filter.dart';
import 'package:deskilo/features/projects/domain/project_work_report.dart';
import 'package:deskilo/features/projects/domain/project_work_sheet.dart';
import 'package:deskilo/features/projects/presentation/project_entry_line.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// An hour of time called [id] at 50.00, before VAT or with it ([gross]) and then [net] cents before it.
ProjectEntry _hour(String id, {bool gross = false, int? net}) => ProjectEntry(
  id: id,
  project: 'p-1',
  kind: ProjectKind.time,
  label: id,
  day: '2026-03-10',
  minutes: 60,
  sell: projectAmount(50),
  sellGross: gross,
  sellNet: net,
  state: ProjectEntryState.ready,
);

/// The draft of an hour at 50.00.
ProjectEntryDraft _draft({required bool gross, bool billable = true}) => ProjectEntryDraft(
  id: 'e-1',
  kind: ProjectKind.time,
  project: 'p-1',
  label: 'Design',
  day: DateTime(2026, 3, 10),
  minutes: 60,
  sell: '50',
  sellGross: gross,
  billable: billable,
);

void main() {
  group('the request', () {
    final sent = <Map<String, Object?>>[];
    setUp(sent.clear);
    final repository = ProjectRepository((_, _, data) async {
      sent.add(data);
      return const {};
    });

    test('a new entry and one made of an event say the choice only when it is made', () async {
      for (final converting in [false, true]) {
        await repository.add('w', _draft(gross: true).under('e-2'), converting: converting);
        await repository.add('w', _draft(gross: false), converting: converting);
      }
      expect([for (final s in sent) (s['sell'], s['sell_gross'])], [('50', true), ('50', null), ('50', true), ('50', null)]);
      expect(sent[1].containsKey('sell_gross'), isFalse);
    });

    test('time without a price brings no choice', () async {
      await repository.add('w', _draft(gross: true, billable: false), converting: false);
      expect(sent.single.containsKey('sell_gross'), isFalse);
    });

    test('a price given later brings its choice', () async {
      await repository.setBillable('w', _hour('a'), billable: true, sell: '60', sellGross: true);
      await repository.setBillable('w', _hour('a'), billable: true, sell: '60');
      await repository.setBillable('w', _hour('a'), billable: false, sellGross: true);
      expect(sent, [
        {'id': 'a', 'project': 'p-1', 'billable': true, 'sell': '60', 'sell_gross': true},
        {'id': 'a', 'project': 'p-1', 'billable': true, 'sell': '60'},
        {'id': 'a', 'project': 'p-1', 'billable': false},
      ]);
    });
  });

  test('the answer says the choice and what it comes to before VAT; without them it is a price before VAT', () async {
    final row = {'project': 'p-1', 'kind': 'Time', 'label': 'A', 'day': '2026-03-10', 'minutes': 60, 'sell': 50, 'state': 'ready'};
    final repository = ProjectRepository(
      (_, _, _) async => {
        'entries': [
          {...row, 'id': 'a', 'sell_gross': true, 'sell_net': 4167},
          {...row, 'id': 'b', 'sell_gross': true},
          {...row, 'id': 'c'},
        ],
      },
    );
    final read = (await repository.work('w', 'p-1')).entries;
    expect([for (final e in read) (e.sellGross, e.sellNet)], [(true, 4167), (true, null), (false, null)]);
  });

  test('the line of an entry says that the VAT is in its price', () async {
    await initializeDateFormatting();
    final en = AppLocalizationsEn();
    const format = AppFormat(locale: 'en_GB', currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday);
    String line(ProjectEntry e) => projectEntryLine(en, format, null, e, null);
    expect(line(_hour('a', gross: true, net: 4167)), '10 Mar 2026 · 1 h × €50.00 = €50.00 ${en.standaloneInvoiceLineGrossMark}');
    expect(line(_hour('b')), '10 Mar 2026 · 1 h × €50.00 = €50.00');
  });

  group('a sum before VAT', () {
    final mixed = [_hour('a', gross: true, net: 4167), _hour('b')], untold = [...mixed, _hour('c', gross: true)];

    /// The report over [entries].
    ProjectWorkReport report(List<ProjectEntry> entries) => ProjectWorkReport.of(
      entries,
      const ProjectWorkFilter(),
      today: '2026-03-12',
      digits: 2,
      seesCost: false,
    );

    test('of the invoice takes both kinds of price', () {
      final choice = ProjectInvoiceChoice.of(mixed, today: '2026-03-12');
      expect('${choice.total(2)}', '91.67');
    });

    test('of the invoice is none while one amount is not known', () {
      expect(ProjectInvoiceChoice.of(untold, today: '2026-03-12').total(2), isNull);
    });

    test('of the report takes both, and is none while one is not known', () {
      expect((report(mixed).totals.net, report(untold).totals.net), (9167, null));
    });

    test('stands in the file beside the price with the VAT in it, which has a column of its own', () {
      final words = ProjectWorkWords(
        titleOf: (c) => c.name,
        kindOf: (_) => '',
        personOf: (_) => '',
        supplierOf: (_) => '',
        milestoneOf: (_) => '',
        quantityOf: (_) => '',
        stateOf: (_) => '',
      );
      final table = ProjectWorkTable.of(report(untold), milestones: false, words: words, formats: (
        day: (day) => day,
        time: (minutes) => '$minutes',
        money: (minor) => '$minor',
        price: (price) => '$price',
      ));
      expect(table.headings.sublist(6, 9), ['price', 'priceWithVat', 'net']);
      expect([for (final row in table.rows) row.sublist(6, 9)], [['', '50', '4167'], ['50', '', '5000'], ['', '50', '']]);
      List<String> lines(List<ProjectEntry> entries) => utf8
          .decode(projectWorkCsv(report(entries), currency: 'EUR', milestones: false, head: const [], words: words))
          .replaceAll('"', '')
          .split('\r\n');
      expect(lines(untold).sublist(1, 5), [
        'day,kind,description,person,minutes,quantity,price,priceWithVat,net,state',
        '2026-03-10,,a,,60,,,50.00,41.67,',
        '2026-03-10,,b,,60,,50.00,,50.00,',
        '2026-03-10,,c,,60,,,50.00,,',
      ]);
      expect(lines([_hour('b')])[1], 'day,kind,description,person,minutes,quantity,price,net,state');
    });
  });
}
