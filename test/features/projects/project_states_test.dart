// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How far the time and the sales of a project are, as the book reads it: what may be invoiced, billed and taken out by
// it, what a sale with a quantity comes to and how its line says it, what the app sends for an invoice, and what it
// reads of a refusal.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/projects/application/project_actions.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_draft.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:deskilo/features/projects/presentation/project_entry_line.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The book the server answers for [entries].
Future<ProjectBook> _read(List<ProjectRow> entries) =>
    openBook(ProjectRepository(FakeProjectDoor(entries: entries).call), ws);

/// The server's refusal with the keys [details].
Refusal _refusal(String details) => Refusal(code: DkCode.dkg11, message: 'refused', details: details);

void main() {
  test('an entry says how far it is; a word of a newer server offers nothing', () async {
    final book = await _read([
      {...entry('a', 'Time'), 'state': 'ready'},
      {...entry('b', 'Time'), 'state': 'in_review', 'invoice': 'd-1'},
      {...entry('c', 'Sale'), 'state': 'invoiced', 'invoice': 'd-2'},
      {...entry('d', 'Sale'), 'state': 'not_billable'},
      {...entry('e', 'Sale'), 'state': 'held_back'},
      entry('f', 'Event'),
    ]);
    expect(book.entries.map((e) => e.state), [
      ProjectEntryState.ready, ProjectEntryState.inReview, ProjectEntryState.invoiced, //
      ProjectEntryState.notBillable, ProjectEntryState.unknown, null,
    ]);
    expect(book.knowsStates, isTrue, reason: 'an event has no state');
    expect(projectInvoiceable(book.entries).map((e) => e.id), ['a']);
    expect(book.entries.where((e) => e.draftable).map((e) => e.id), ['a']);
    expect(book.entries.where((e) => e.removable).map((e) => e.id), ['a', 'd', 'f']);
  });

  test('work whose line was taken out of a draft is offered again, with its bill, and stays in the project', () async {
    final e = (await _read([
      {...entry('a', 'Time', supplier: 's-1'), 'state': 'ready', 'bill': 'b-1'},
    ])).entries.single;
    expect((e.invoiceable, e.draftable, e.makesBothDrafts, e.removable), (true, true, false, false));
  });

  test('the bill of invoiced work can still be made', () async {
    final e = (await _read([
      {...entry('a', 'Time', supplier: 's-1'), 'state': 'invoiced', 'invoice': 'd-1'},
    ])).entries.single;
    expect((e.invoiceable, e.draftable, e.makesBothDrafts), (false, true, false));
  });

  test('a server of before says no state: what is on no document may be invoiced', () async {
    final book = await _read([
      entry('a', 'Time'),
      {...entry('b', 'Sale'), 'invoice': 'd-1'},
    ]);
    expect(book.knowsStates, isFalse);
    expect(projectInvoiceable(book.entries).map((e) => e.id), ['a']);
  });

  test('a sale counts its quantity, for the price and for the cost, and its line says it', () async {
    final e = (await _read([
      {
        ...entry('a', 'Sale', supplier: 's-1'),
        'sell': 120, 'cost_net': 70.5, 'quantity': 4, 'unit': 'piece', 'item': 'i-1', 'variant': 'v-1', //
      },
    ])).entries.single;
    expect((e.quantity, e.unit, e.item, e.variant), (projectAmount(4), 'piece', 'i-1', 'v-1'));
    expect(projectEntryTotal(e, e.sell!, 2), projectAmount(480));
    expect(projectEntryTotal(e, e.costNet!, 2), projectAmount(282));
    expect(projectQuantityAmount(projectAmount(0.33), projectAmount(1.5), 2), projectAmount(0.5), reason: 'half up');
    final line = projectEntryLine(
      AppLocalizationsEn(),
      const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday),
      null,
      e,
      'Atelier Plume',
    );
    expect(line, contains('4 pieces × €120.00 = €480.00'));
    expect(line, contains('€282.00'));
  });

  test('the app sends the choice, the bills and the goods only when they are given', () async {
    final sent = <(String, ProjectRow)>[];
    final actions = ProjectActions(
      ProjectRepository((w, op, data) async {
        sent.add((op, data));
        return op == 'invoice'
            ? {
                'draft_id': 'd-1',
                'bills': ['b-1'],
              }
            : {};
      }),
    );
    final made = await actions.invoice(ws, 'p-1', requestId: 'r-1', entries: ['a'], bills: true);
    expect(made.bills, ['b-1']);
    await actions.invoice(ws, 'p-1', requestId: 'r-2');
    final e = (await _read([entry('a', 'Time')])).entries.single;
    await actions.setBillable(ws, e, billable: false);
    await actions.close(ws, 'p-1');
    await actions.reopenProject(ws, 'p-1');
    expect(
      sent,
      [
            (
              'invoice',
              {
                'project': 'p-1',
                'request_id': 'r-1',
                'entries': ['a'],
                'bills': true,
              },
            ),
            ('invoice', {'project': 'p-1', 'request_id': 'r-2'}),
            ('set_billable', {'id': 'a', 'project': e.project, 'billable': false}),
            ('close_project', {'project': 'p-1'}),
            ('reopen_project', {'project': 'p-1'}),
          ]
          .map((s) => predicate(((String, ProjectRow) x) => x.$1 == s.$1 && equals(s.$2).matches(x.$2, {}), '$s'))
          .toList(),
    );

    sent.clear();
    final repository = ProjectRepository((w, op, data) async {
      sent.add((op, data));
      return {};
    });
    ProjectEntryDraft sale({String? quantity, String? item}) => ProjectEntryDraft(
      id: 's',
      kind: ProjectKind.sale,
      project: 'p-1',
      label: 'Lamp',
      day: DateTime(2026, 12, 12),
      minutes: 1, //
      sell: '120',
      quantity: quantity,
      item: item,
    );
    await repository.add(ws, sale(), converting: false);
    await repository.add(ws, sale(quantity: '4', item: 'i-1').under('t'), converting: false);
    const goods = ['quantity', 'unit', 'item', 'variant'];
    expect(goods.where(sent.first.$2.containsKey), isEmpty);
    expect(goods.where(sent.last.$2.containsKey), ['quantity', 'item'], reason: 'also under a new id');
  });

  test('a closed project says its day', () async {
    final door = FakeProjectDoor();
    door.projects.single['closed_on'] = '2026-12-20';
    final project = (await openBook(ProjectRepository(door.call), ws)).projects.single;
    expect((project.closed, project.closedOn), (true, '2026-12-20'));
  });

  test('a refusal says which work is not ready, the days of the rates, what is open, and that a project is closed', () {
    final notReady = _refusal(
      '{"field": "entries", "reason": "not_ready", "entries": [{"id": "a", "state": "in_review", "draft": "d-1"}, '
      '{"id": "b", "state": "not_billable"}, {"id": "c", "state": "unknown"}, {"id": "d", "state": "supplier"}, '
      '{"id": "e", "state": "held_back"}]}',
    );
    expect(projectEntriesNotReady(notReady), [
      (id: 'a', why: ProjectNotReady.inReview, draft: 'd-1'),
      (id: 'b', why: ProjectNotReady.notBillable, draft: null),
      (id: 'c', why: ProjectNotReady.unknown, draft: null),
      (id: 'd', why: ProjectNotReady.supplier, draft: null),
      (id: 'e', why: ProjectNotReady.unknown, draft: null),
    ]);
    expect(entriesOutsideProject(notReady), isNull, reason: 'that key is a count only for new dates');

    final rates = _refusal('{"field": "entries", "reason": "mixed_rates", "days": ["2026-12-30", "2027-01-01"]}');
    expect(projectRateDays(rates), ['2026-12-30', '2027-01-01']);
    final open = _refusal('{"field": "project", "reason": "open_work", "ready": 3, "in_review": 1}');
    expect(projectOpenWork(open), (ready: 3, inReview: 1, awaiting: 0), reason: 'an older server counts no waiting time');
    final waits = _refusal('{"field": "project", "reason": "open_work", "ready": 0, "in_review": 0, "awaiting": 2}');
    expect(projectOpenWork(waits), (ready: 0, inReview: 0, awaiting: 2));
    final closed = _refusal('{"field": "project", "reason": "closed"}');
    expect(projectClosed(closed), isTrue);
    expect([...projectEntriesNotReady(closed), ...projectRateDays(open)], isEmpty);
    expect(projectOpenWork(rates), isNull);
    expect(projectClosed(open), isFalse);
  });
}
