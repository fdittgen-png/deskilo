// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The engagements page by the room it has. Invariant: at the desk the
// engagements are a table over the window -- what, quantity, customer, source,
// state, last step, invoiced -- filtered by a chip per state and by typing
// (what is ordered, the customer, a reference); on a phone they are two-line
// cards with a chevron. A row opens its engagement beside the table on a large
// window and as a page of its own below it, and a window dragged narrow and
// wide again keeps it open. "New engagement" is the one filled action of the
// page (in the bar, under the thumb on a phone). At every width, in the five
// languages and at 1.3 text, nothing overflows, no title is cut and every
// control is a named target of 48 dp.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/fake_service_fulfilments.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/records_table_footer.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/core/ui/loading_view.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilment_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilments_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/service_fulfilment_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';

final _en = AppLocalizationsEn();
final _now = DateTime.utc(2026, 11, 21, 10);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Atelier Lumi',
    city: 'Pezenas',
    countryCode: 'FR',
  ),
);

const _nord = BillingParty(
  subjectId: 'c-2',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Nordlicht GmbH',
    city: 'Hamburg',
    countryCode: 'DE',
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Three engagements: `fulfilment-1` ordered, `fulfilment-2` started,
/// `fulfilment-3` done.
Future<void> _seed(FakeServiceFulfilmentRepository repo) async {
  for (final (n, (customer, what, quantity, unit, steps)) in const [
    ('c-1', 'Coaching', '12.5', 'h', <FulfilmentState>[]),
    ('c-2', 'Workshop on site', '2', 'day', [FulfilmentState.started]),
    (
      'c-1',
      'Lighting plan',
      '1',
      '',
      [FulfilmentState.started, FulfilmentState.done],
    ),
  ].indexed) {
    final made = await repo.openDirect(
      'ws-1',
      requestId: 'seed-$n',
      input: DirectEngagementInput(
        subjectId: customer,
        description: what,
        quantity: quantity,
        unit: unit,
      ),
    );
    var at = made.fulfilment;
    for (final to in steps) {
      at = await repo.transition(
        'ws-1',
        at.id,
        expectedRevision: at.revision,
        to: to,
        requestId: 'seed-$n-${to.wire}',
      );
    }
  }
}

Future<void> _open(
  WidgetTester tester,
  Size size, {
  String initial = '/money/engagements',
  Locale? locale,
  double? textScale,
  bool seeded = true,
  String? numbers,
  List<Override> more = const [],
}) async {
  final customers = FakeBillingCustomerRepository()
    ..seed('ws-1', _lumi)
    ..seed('ws-1', _nord);
  final engagements = FakeServiceFulfilmentRepository(
    workspaceId: 'ws-1',
    quotes: FakeCustomerQuoteRepository(clock: () => _now),
    invoices: () => const [],
    matches: () => const {},
    hasCustomer: (id) => id == 'c-1' || id == 'c-2',
    actor: () => 'owner',
    clock: () => _now,
  );
  // made before the page reads: the list and an open engagement are read
  // at the same time
  if (seeded) await _seed(engagements);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/money/engagements',
        builder: (_, _) => const ServiceFulfilmentsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, s) => recordPage(
              context,
              s,
              (id) => ServiceFulfilmentScreen(fulfilmentId: id),
            ),
          ),
        ],
      ),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    locale: locale,
    textScale: textScale,
    overrides: [
      // [numbers] is the reader's own format, where a test reads a figure
      if (numbers == null)
        ...standardTestOverrides()
      else ...[
        ...standardTestOverrides(pinFormats: false),
        ...formatPinOverrides(locale: numbers),
      ],
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      serviceFulfilmentRepositoryProvider.overrideWithValue(engagements),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.serviceFulfilment,
      }),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
      ...more,
    ],
  );
  await _settle(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

Rect _rect(WidgetTester tester, String key) => tester.getRect(_key(key));

Set<String> _problems(
  WidgetTester tester,
  double width,
  List<String> details,
) => {
  ...guardProblems(tester, width: width),
  ...cutInformationProblems(details: details),
};

void main() {
  // the guards measure labels and titles: in the app's font, not the test's squares
  setUpAll(loadRealFonts);

  testWidgets('at the desk the engagements are a table over the window, a '
      'column for each thing a person scans for', (tester) async {
    await _open(tester, const Size(1440, 900));
    final header = find.byType(RecordsHeader<ServiceFulfilment>);
    expect(header, findsOneWidget);
    for (final title in [
      _en.engagementFieldDescription,
      _en.standaloneInvoiceLineQuantity,
      _en.invoicingColCustomer,
      _en.taxRefSource,
      _en.invoicingColStatus,
      _en.engagementLastStep,
      _en.engagementBilledOn,
    ]) {
      expect(
        find.descendant(of: header, matching: find.text(title.toUpperCase())),
        findsOneWidget,
        reason: title,
      );
    }
    // the page uses the window, not a column in its middle
    expect(tester.getSize(header).width, greaterThan(1400));
    expect(find.text('Coaching'), findsOneWidget);
    expect(find.text('12.5 hours'), findsOneWidget);
    expect(find.text('Nordlicht GmbH'), findsOneWidget);
    expect(find.text(_en.engagementDirect), findsNWidgets(3));
    expect(
      tester.widget(_key('engagement-state-fulfilment-2')),
      isA<StatusChip>().having((c) => c.tone, 'tone', StatusTone.warn),
    );
    // the one filled action of the page is in its bar
    expect(tester.widget(_key('engagement-new')), isA<FilledButton>());
    expect(
      _rect(tester, 'engagement-new').bottom,
      lessThan(tester.getRect(header).top),
    );
  });

  testWidgets('the quantity is in the reader\'s number format', (tester) async {
    await _open(
      tester,
      const Size(1440, 900),
      locale: const Locale('fr'),
      numbers: 'fr_FR',
    );
    expect(find.text('12,5 heures'), findsOneWidget);
    expect(find.textContaining('12.5'), findsNothing);
  });

  testWidgets('a chip keeps the engagements of one state, and typing reads '
      'what is ordered and the customer', (tester) async {
    await _open(tester, const Size(1440, 900));
    await tester.tap(_key('records-chip-started'));
    await _settle(tester);
    expect(_key('engagement-row-fulfilment-2'), findsOneWidget);
    expect(_key('engagement-row-fulfilment-1'), findsNothing);
    await tester.tap(_key('records-chip-started'));
    await _settle(tester);

    await tester.enterText(_key('records-filter'), 'lumi');
    await _settle(tester);
    expect(_key('engagement-row-fulfilment-1'), findsOneWidget);
    expect(_key('engagement-row-fulfilment-3'), findsOneWidget);
    expect(_key('engagement-row-fulfilment-2'), findsNothing);

    await tester.enterText(_key('records-filter'), 'workshop');
    await _settle(tester);
    expect(_key('engagement-row-fulfilment-2'), findsOneWidget);
    expect(_key('engagement-row-fulfilment-1'), findsNothing);

    // a search without a match keeps the table and its filter: the footer
    // counts none of three
    await tester.enterText(_key('records-filter'), 'nothing like it');
    await _settle(tester);
    expect(_key('engagement-row-fulfilment-2'), findsNothing);
    expect(_key('records-filter'), findsOneWidget);
    expect(find.byType(RecordsFooter), findsOneWidget);
    expect(_key('engagements-empty'), findsNothing);
  });

  testWidgets('on a phone an engagement is a two-line card with a chevron, '
      'and New engagement is the bar under the thumb', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byType(RecordsHeader<ServiceFulfilment>), findsNothing);
    final card = _key('engagement-row-fulfilment-1');
    expect(tester.widget(card), isA<ListTile>());
    expect(find.text('12.5 hours · Coaching'), findsOneWidget);
    expect(
      find.text('Atelier Lumi · ${_en.engagementDirect}'),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.chevron_right)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(StatusChip)),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: _key('engagement-new'),
        matching: find.byType(BottomActionBar),
      ),
      findsOneWidget,
    );
    expect(visibleFilledButtons(), 1);
  });

  testWidgets('with no engagement the empty state says what the page is for', (
    tester,
  ) async {
    await _open(tester, const Size(1440, 900), seeded: false);
    expect(_key('engagements-empty'), findsOneWidget);
    expect(find.text(_en.engagementsEmpty), findsOneWidget);
    expect(find.text(_en.engagementsIntro), findsOneWidget);
  });

  testWidgets('with engagements the paragraph is not repeated above them', (
    tester,
  ) async {
    await _open(tester, const Size(1440, 900));
    expect(find.text(_en.engagementsIntro), findsNothing);
  });

  testWidgets('while the business is read the page waits, it is not blank', (
    tester,
  ) async {
    final never = Completer<Workspace?>();
    await _open(
      tester,
      const Size(1440, 900),
      more: [currentWorkspaceProvider.overrideWith((ref) => never.future)],
    );
    expect(find.byType(LoadingView), findsOneWidget);
    expect(_key('engagement-new'), findsNothing);
  });

  testWidgets('on a large window a row opens its engagement beside the '
      'table, and the cross closes it', (tester) async {
    await _open(tester, const Size(1440, 900));
    await tester.tap(_key('engagement-row-fulfilment-2'));
    await _settle(tester);
    final header = find.byType(RecordsHeader<ServiceFulfilment>);
    expect(header, findsOneWidget);
    expect(find.text('2 days · Workshop on site'), findsOneWidget);
    expect(tester.widget(_key('engagement-state')), isA<StatusChip>());
    expect(
      _rect(tester, 'engagement-title').left,
      greaterThan(tester.getRect(header).right - 1),
    );
    // beside the record the table keeps what names a row and its state
    expect(
      find.descendant(
        of: header,
        matching: find.text(_en.invoicingColStatus.toUpperCase()),
      ),
      findsOneWidget,
    );
    expect(_key('engagement-step-done'), findsOneWidget);
    expect(find.text(_en.settingHistory), findsOneWidget);
    expect(find.text(_en.engagementBilledOn), findsOneWidget);

    await tester.tap(_key('engagement-close'));
    await _settle(tester);
    expect(_key('engagement-title'), findsNothing);
    expect(tester.getSize(header).width, greaterThan(1400));
  });

  testWidgets('on a phone a card opens its engagement as a page of its own', (
    tester,
  ) async {
    await _open(tester, const Size(390, 844));
    await tester.tap(_key('engagement-row-fulfilment-1'));
    await _settle(tester);
    expect(_key('engagement-title'), findsOneWidget);
    expect(_key('engagement-close'), findsNothing);
    expect(_key('engagement-row-fulfilment-1'), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.pageBack();
    await _settle(tester);
    expect(_key('engagement-row-fulfilment-1'), findsOneWidget);
  });

  testWidgets('a window dragged narrow and wide again keeps the engagement '
      'open', (tester) async {
    await _open(tester, const Size(1440, 900));
    await tester.tap(_key('engagement-row-fulfilment-2'));
    await _settle(tester);
    expect(_key('engagement-close'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await _settle(tester);
    // #4638 -- as a page, its line also names the bar
    expect(find.text('2 days · Workshop on site'), findsNWidgets(2));
    expect(_key('engagement-step-done'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1440, 900);
    await _settle(tester);
    expect(find.text('2 days · Workshop on site'), findsOneWidget);
    expect(_key('engagement-close'), findsOneWidget);
    expect(find.byType(RecordsHeader<ServiceFulfilment>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a window dragged narrow and wide again keeps what was typed '
      'for a new engagement', (tester) async {
    await _open(tester, const Size(1440, 900));
    await tester.tap(_key('engagement-new'));
    await _settle(tester);
    final what = find.descendant(
      of: _key('engagement-direct-description'),
      matching: find.byType(EditableText),
    );
    await tester.enterText(what, 'Lighting audit');

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      tester.view.physicalSize = size;
      await _settle(tester);
      expect(find.text('Lighting audit'), findsOneWidget, reason: '$size');
      expect(_key('engagement-direct-save'), findsOneWidget, reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('Tab walks the bar, then the filter and its chips, then the '
      'table from its headings', (tester) async {
    await _open(tester, const Size(1440, 900));
    final order = <String>[];
    for (var i = 0; i < 16; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) continue;
      focused.visitAncestorElements((e) {
        final key = e.widget.key;
        if (key is ValueKey<String> &&
            (key.value.startsWith('engagement-') ||
                key.value.startsWith('records-'))) {
          if (!order.contains(key.value)) order.add(key.value);
          return false;
        }
        return true;
      });
    }
    int at(String key) => order.indexOf(key);
    expect(at('engagement-new'), 0, reason: '$order');
    expect(at('records-filter'), greaterThan(at('engagement-new')));
    expect(at('records-chip-ordered'), greaterThan(at('records-filter')));
    expect(
      at('records-chip-cancelled'),
      greaterThan(at('records-chip-ordered')),
    );
    expect(
      at('records-sort-what'),
      greaterThan(at('records-chip-cancelled')),
      reason: '$order',
    );
  });

  for (final width in const [390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    for (final (name, address) in const [
      ('list', '/money/engagements'),
      ('open engagement', '/money/engagements/fulfilment-2'),
    ]) {
      testWidgets('at ${width.toInt()} the $name breaks no rule', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await _open(tester, Size(width, 900), initial: address);
        expect(
          _key('engagement-title'),
          address.endsWith('-2') ? findsOneWidget : findsNothing,
        );
        final details = <String>[];
        expect(
          _problems(tester, width, details),
          isEmpty,
          reason: details.join('\n'),
        );
        semantics.dispose();
      });
    }
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final width in const [390.0, 1440.0]) {
      for (final (name, address) in const [
        ('list', '/money/engagements'),
        ('open engagement', '/money/engagements/fulfilment-2'),
      ]) {
        testWidgets('in ${locale.languageCode} at ${width.toInt()} and 1.3 '
            'text the $name breaks no rule', (tester) async {
          final semantics = tester.ensureSemantics();
          await _open(
            tester,
            Size(width, 900),
            initial: address,
            locale: locale,
            textScale: 1.3,
          );
          final details = <String>[];
          expect(
            _problems(tester, width, details),
            isEmpty,
            reason: details.join('\n'),
          );
          semantics.dispose();
        });
      }
    }
  }
}
