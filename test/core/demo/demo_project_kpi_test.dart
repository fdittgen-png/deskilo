// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours and the margin over all projects of the Demo: out of the same entries, invoices and bills as its project pages.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_project_kpi.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/project_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

/// Two projects over a money store of their own, on the Demo's day, 13 May 2026.
class _Desk {
  final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
  late final door = demoProjects(() => money.standaloneInvoiceCommands, FakePurchaseRepository.new);

  Future<void> project(String id, String title) => door('w', 'create', {
    'id': id, 'title': title, 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-01-01', 'ends': null, 'hours': null, 'budget': null,
  });

  /// Records an hour at 80.00 on [day], unless [more] says otherwise.
  Future<void> work(String id, String project, String day, [ProjectRow more = const {}]) => door('w', 'add', {
    'id': id, 'project': project, 'kind': 'Time', 'label': 'Design', 'day': day, 'minutes': 60, 'sell': '80', ...more,
  });

  Future<ProjectRow> ask(String op, String from, String to) => door('w', op, {'from': from, 'to': to});
}

void main() {
  test('the hours count by the day of the work, up to today, by project and with the suppliers in one line', () async {
    final desk = _Desk();
    await desk.project('p-1', 'Website');
    await desk.project('p-2', 'Logo');
    await desk.work('a', 'p-1', '2026-04-30', {'minutes': 600});
    await desk.work('b', 'p-1', '2026-05-04', {'minutes': 90});
    await desk.work('c', 'p-2', '2026-05-13', {'minutes': 120, 'billable': false, 'sell': null});
    await desk.work('d', 'p-2', '2026-05-12', {'minutes': 30, 'supplier': 's-1'});
    await desk.work('e', 'p-1', '2026-05-14', {'minutes': 480});
    final may = await desk.ask(demoProjectFigureOps.hours, '2026-05', '2026-05');
    expect((may['minutes'], may['billable_minutes']), (240, 120), reason: 'neither April nor tomorrow');
    expect([for (final p in may['projects']! as List) ((p as Map)['title'], p['minutes'], p['billable_minutes'])], [
      ('Logo', 150, 30),
      ('Website', 90, 90),
    ]);
    final people = (may['people']! as List).cast<Map<String, Object?>>();
    expect(people.where((p) => p['external'] == true).map((p) => (p['member_id'], p['minutes'])), [(null, 30)]);
    expect(may['reasons'], ['period_not_over']);
    final april = await desk.ask(demoProjectFigureOps.hours, '2026-04', '2026-04');
    expect(april['minutes'], 600);
    expect(april['reasons'], isEmpty);
  });

  test('the margin is what was invoiced less what the work cost, and is not named beside a cost with VAT', () async {
    final desk = _Desk();
    await desk.project('p-1', 'Website');
    // the draft is due on the last day of the work, so work of today can be invoiced today
    await desk.work('a', 'p-1', '2026-05-13', {'cost_net': '30'});
    final before = await desk.ask(demoProjectFigureOps.margin, '2026-05', '2026-05');
    expect((before['sales_minor'], before['cost_minor'], before['margin_minor']), ('0', '3000', '-3000'));

    final draft = (await desk.door('w', 'invoice', {'project': 'p-1'}))['draft_id']! as String;
    final commands = desk.money.standaloneInvoiceCommands;
    await commands.issue(
      workspaceId: 'w',
      draftId: draft,
      revision: commands.drafts[draft]!.revision,
      requestId: 'issue-1',
    );
    final after = await desk.ask(demoProjectFigureOps.margin, '2026-05', '2026-05');
    expect((after['sales_minor'], after['cost_minor'], after['margin_minor']), ('8000', '3000', '5000'));

    await desk.work('b', 'p-1', '2026-05-05', {'cost': '12'});
    final unknown = await desk.ask(demoProjectFigureOps.margin, '2026-05', '2026-05');
    expect((unknown['margin_minor'], unknown['costs_with_vat']), (null, 1));
    expect(unknown['reasons'], contains('costs_with_vat'));
    final june = await desk.ask(demoProjectFigureOps.margin, '2026-06', '2026-06');
    expect(june['sales_minor'], '0', reason: 'the invoice counts in its own month only');
    expect(june['projects'], isEmpty);
  });

  test('over all months the hours are those on the pages of the projects', () async {
    final visit = DemoVisit();
    final look = await visit.lookAs(DemoPersona.owner);
    await visit.openSpace(demoFreelancerSpaceId);
    final door = look.read(projectCommandProvider);
    final book = await door(demoFreelancerSpaceId, 'list', const {});
    final k = await look
        .read(projectKpiRepositoryProvider)
        .hours(demoFreelancerSpaceId, fromMonth: '2000-01', toMonth: '2026-12');
    expect(k.minutes, greaterThan(0));
    final counted = {for (final p in k.projects) p.projectId: p.minutes};
    for (final p in (book['projects']! as List).cast<ProjectRow>()) {
      final page = await door(demoFreelancerSpaceId, 'overview', {'project': p['id']});
      expect(counted[p['id']] ?? 0, page['minutes_posted'], reason: '${p['title']}');
    }
    expect(k.people.fold(0, (sum, p) => sum + p.minutes), k.minutes);
    expect(k.projects.fold(0, (sum, p) => sum + p.minutes), k.minutes);
  });

  test('a person without the right to the margin is refused it and reads the hours', () async {
    final visit = DemoVisit();
    final look = await visit.lookAs(
      DemoPersona.owner,
      more: [
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.viewAnalytics,
          WorkspacePermission.issueInvoices,
        }),
      ],
    );
    final figures = look.read(projectKpiRepositoryProvider);
    await expectLater(
      figures.margin(demoFreelancerSpaceId, fromMonth: '2026-05', toMonth: '2026-05'),
      throwsA(isA<KpiForbidden>()),
    );
    expect((await figures.hours(demoFreelancerSpaceId, fromMonth: '2026-05', toMonth: '2026-05')).fromMonth, '2026-05');
  });
}
