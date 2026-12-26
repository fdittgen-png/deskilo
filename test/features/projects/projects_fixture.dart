// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects screens over a scripted projects door: one customer, one
// supplier, a book the test writes, every call recorded, and the operations
// the server refuses.
import 'package:deskilo/core/demo/data/demo_project_parts.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/presentation/project_record_screen.dart';
import 'package:deskilo/features/projects/presentation/projects_screen.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final en = AppLocalizationsEn();
/// The workspace the fake workspace repository serves.
const ws = 'ws-1';

const customer = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', countryCode: 'FR'),
);

const supplier = Supplier(id: 's-1', number: '1', name: 'Studio Nord');

/// The business's service categories: 'Design' and 'Review'.
InMemoryServiceCategories categories() => InMemoryServiceCategories.starter(ws, const ['Design', 'Review']);

/// The id of the 'Design' category of [categories].
const designCategory = '$ws-cat-s0';

/// A project; its [category] names [categoryId], or (null) is a text kept from before.
ProjectRow project({
  String id = 'p-1',
  String title = 'Website',
  String category = 'Design',
  String? categoryId = designCategory,
}) => {
  'id': id,
  'title': title,
  'category': category,
  'category_id': categoryId,
  'customer': 'c-1',
  'starts': '2026-11-01',
  'ends': null,
  'hours': 10,
  'budget': 1000,
};

ProjectRow entry(
  String id,
  String kind, {
  String label = 'Design',
  int minutes = 90,
  num? sell = 80,
  String? atTime,
  String? supplier,
  String? invoice,
  String? bill,
}) => {
  'id': id,
  'project': 'p-1',
  'kind': kind,
  'label': label,
  'day': '2026-12-12',
  'at_time': atTime,
  'minutes': minutes,
  'supplier': supplier,
  'sell': sell,
  'cost': supplier == null ? null : 40,
  'invoice': invoice,
  'bill': bill,
};

/// The projects of [repository] with the entries of 'p-1', as its page reads them.
Future<ProjectBook> openBook(ProjectRepository repository, String w) async =>
    (await repository.projects(w)).withWork(await repository.work(w, 'p-1'));

/// The scripted door: [projects] and [entries] answer the parts of the book; an operation
/// in [refused] throws, one in [failures] throws its error; [answers] gives
/// an operation its object.
class FakeProjectDoor {
  FakeProjectDoor({List<ProjectRow>? projects, List<ProjectRow>? entries})
    : projects = projects ?? [project()],
      entries = entries ?? [];

  final List<ProjectRow> projects, entries;
  final refused = <String>{};
  final failures = <String, Exception>{};
  final answers = <String, ProjectRow>{};
  final calls = <(String, ProjectRow)>[];

  List<(String, ProjectRow)> callsOf(String op) => [
    for (final c in calls)
      if (c.$1 == op) c,
  ];

  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    calls.add((op, data));
    if (refused.contains(op)) throw StateError('refused $op');
    if (failures[op] case final error?) throw error;
    if (demoProjectParts.contains(op)) {
      return demoProjectPart({'projects': projects, 'entries': entries}, op, data, buys: true);
    }
    return answers[op] ?? {};
  }
}

/// The Demo's book behind a connection that loses the next [lost] answers of an operation: the work is done, the app
/// hears nothing.
class LossyDoor extends FakeProjectDoor {
  LossyDoor() : super(projects: [], entries: []);

  /// The book itself, asked behind the connection's back.
  final server = demoProjects(
    () => throw StateError('no sales in this test'),
    () => throw StateError('no purchases in this test'),
  );
  final lost = <String, int>{};

  /// What the test filed under [list] ('projects' or 'entries'): without the example project the Demo starts with.
  Future<List<ProjectRow>> held(String list) async => [
    for (final row in (await server(ws, 'list', {}))[list]! as List<ProjectRow>)
      if ((list == 'projects' ? row['id'] : row['project']) != _demoExample) row,
  ];

  /// The example project of the Demo.
  static const _demoExample = 'studio-project-open-house';

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    calls.add((op, data));
    if (failures[op] case final error?) throw error;
    final answer = await server(w, op, data);
    final open = lost[op] ?? 0;
    if (open == 0) return answer;
    lost[op] = open - 1;
    throw Exception('SocketException: Connection reset by peer');
  }
}

/// Pumps the Sales projects at [at] for a person who issues invoices, over
/// [door], in a window of [size]; the paths they open show their address. [more] overrides what only one test needs; another
/// [locale] than English is loaded by the test first.
Future<void> pumpProjects(
  WidgetTester tester,
  FakeProjectDoor door, {
  String at = Routes.moneyProjects,
  Size size = const Size(900, 1600),
  Set<WorkspacePermission> permissions = const {
    WorkspacePermission.issueInvoices,
  },
  ServiceCategoryRepository? serviceCategories,
  List<BillingParty> customers = const [customer],
  Future<List<Supplier>> Function()? suppliers,
  Set<WorkspaceFeature> features = const {
    WorkspaceFeature.standaloneInvoicing,
    WorkspaceFeature.serviceCategories,
  },
  Clock? clock,
  String currency = 'EUR',
  Locale locale = const Locale('en'),
  List<Override> more = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: Routes.moneyProjects,
        builder: (_, _) => const ProjectsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => recordPage(context, state, (id) => ProjectRecordScreen(projectId: id)),
            routes: [
              GoRoute(path: 'schedule', builder: (_, s) => Text('schedule-${s.pathParameters['id']}')),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/invoices/:id',
        builder: (_, s) => Text('invoice-${s.pathParameters['id']}'),
      ),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('customer-order-${s.pathParameters['id']}')),
      GoRoute(path: '/money/purchase-orders/order/:id', builder: (_, s) => Text('purchase-order-${s.pathParameters['id']}')),
      GoRoute(path: '/money/purchase-orders/new', builder: (_, s) => Text('order-${s.uri.query}')),
      // the purchases as the app draws them: on a large window the list draws the open bill, the bill's page nothing
      GoRoute(
        path: '/money/purchases',
        builder: (_, _) => OpenRecord(
          listPath: '/money/purchases/doc',
          builder: (context, id) => Text(id == null || !recordBesideList(context) ? 'purchases' : 'bill-$id'),
        ),
        routes: [
          GoRoute(
            path: 'doc/:id',
            pageBuilder: (context, state) => recordPage(context, state, (id) => Text('bill-$id')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      // A failed read stays failed until the person asks again.
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(serviceCategories: serviceCategories ?? categories(), clock: clock, pinFormats: false),
        projectCommandProvider.overrideWithValue(door.call),
        billingCustomersProvider.overrideWith((ref, w) async => customers),
        suppliersProvider.overrideWith((ref, w) => suppliers?.call() ?? Future.value([supplier])),
        myPermissionsProvider.overrideWithValue(permissions),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        appFormatProvider.overrideWithValue(
          AppFormat(locale: locale.languageCode == 'de' ? 'de_DE' : 'en_US', currencyCode: currency, clock: ClockPref.h24, weekStart: WeekStartPref.monday),
        ),
        ...more,
      ],
      child: MaterialApp.router(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await settle(tester);
}

/// Opens the part of the project's page called [name].
Future<void> openPart(WidgetTester tester, String name) async {
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('project-tabs')), matching: find.text(name)));
  await settle(tester);
}

/// Lets the reads and the animations finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}
