// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces the owner sets the business up with: what it sells, its sites and the questions it asks.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/workspace/providers/workspace_fields_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.owner, space: 'pezenas', signedIn: true);

/// Every service with its price.
Future<List<String>> _services(RoleApp app) async => [
  for (final s in app.fixture.money.services) '${s.id} ${s.name} ${s.priceCents}',
];

/// Every site with its address.
Future<List<String>> _sites(RoleApp app) async => [
  for (final s in app.fixture.workspaces.sites) '${s.id} ${s.name} ${s.street} ${s.city}',
];

/// Every question the business asks.
Future<List<String>> _questions(RoleApp app) async => [
  for (final q in await app.app.read(workspaceFieldsRepositoryProvider).fetchFields(app.workspace.id))
    '${q.id} ${q.key} ${q.labels}',
];

/// What the role walks.
final ownerWalks = [
  SurfaceWalk(
    'a new service',
    row: 'lib/features/money/presentation/widgets/service_sheet.dart::ServiceEditor.open::showTask>_ServiceSheet',
    page: '/services',
    taps: const ['services-new'],
    facts: (app) async => ['key:services-price'],
    last: 'services-save',
    leave: 'back',
    type: const {'services-name': 'Not kept'},
    store: _services,
  ),
  SurfaceWalk(
    'a service sold today',
    row: 'lib/features/money/presentation/widgets/service_sheet.dart::ServiceEditor.open::showTask>_ServiceSheet',
    page: '/services',
    taps: const ['records-row-service-locker|services-tile-service-locker'],
    facts: (app) async {
      final s = app.fixture.money.services.firstWhere((s) => s.id == 'service-locker');
      return [s.name, 'line:${typed(s.priceCents)}'];
    },
    missing: 'the price names no currency, while the package form on the billing page does',
    last: 'services-save',
    leave: 'back',
    type: const {'services-price': '1'},
    store: _services,
  ),
  SurfaceWalk(
    'a site with its address',
    row: 'lib/features/workspace/presentation/screens/sites_screen.dart::SitesScreen._editSite::showAppDialog>SiteEditDialog',
    page: '/settings/sites',
    taps: const ['records-row-demo-site-studio|site-demo-site-studio'],
    facts: (app) async {
      final s = app.fixture.workspaces.sites.firstWhere((s) => s.id == 'demo-site-studio');
      return [app.workspace.name, s.name, s.street, s.postalCode, s.city];
    },
    last: 'site-save',
    leave: 'sites-cancel',
    store: _sites,
  ),
  SurfaceWalk(
    'a package sold today',
    row: 'lib/features/money/presentation/widgets/billing_package_sheet.dart::showPackageEditSheet::showTask>-',
    page: '/billing',
    taps: const ['records-row-package-5|records-card-package-5'],
    facts: (app) async {
      final p = app.fixture.money.packages.firstWhere((p) => p.id == 'package-5');
      return [p.name, 'line:${p.days}', amount(p.priceCents), app.workspace.currencyCode];
    },
    last: 'billing-package-edit-save',
    leave: 'form-sheet-cancel',
    type: const {'billing-package-edit-name': 'Not kept'},
  ),
  SurfaceWalk(
    'a question asked today',
    row: 'lib/features/workspace/presentation/screens/questions_screen.dart::_QuestionsScreenState._edit::showTask>QuestionEditorSheet',
    page: '/settings/questions',
    taps: const ['records-row-company|questions-row-company'],
    facts: (app) async {
      final all = await app.app.read(workspaceFieldsRepositoryProvider).fetchFields(app.workspace.id);
      return all.firstWhere((q) => q.key == 'company').labels.values.toList();
    },
    last: 'question-editor-save',
    leave: 'back',
    store: _questions,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkOwner() => walkRole(
  'owner',
  _walker,
  ownerWalks,
  writes: const [
    SurfaceWrite(
      'a price changed is the same from the master data',
      page: '/services',
      open: ['records-row-service-printing|services-tile-service-printing'],
      type: {'services-price': '0.35'},
      save: 'services-save',
      store: _services,
      added: 0,
      listed: ['0.35'],
      secondPage: '/settings/master-data',
      reopen: ['master-data-card-services', 'records-row-service-printing|services-tile-service-printing'],
      detail: ['0.35'],
    ),
  ],
);
