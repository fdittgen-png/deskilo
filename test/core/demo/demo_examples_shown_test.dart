// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An example of the Demo's entry keeps the promise of its title: the page it opens shows at least one record of the kind
// the title names, taken from the business it opens in. That holds on a phone, on a tablet and at a desk, in the light and
// in the dark look, and in each of the five languages; and the page is drawn without a fault in every one of them.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_stock_kit.dart';
import 'package:deskilo/features/money/domain/service_session_facts.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/demo_page_orders.dart' show demoWordsShown;

/// The looks an example is opened in: every width with both, every language at least once.
const _looks = [
  (width: 390.0, look: ThemeMode.light, language: 'en'),
  (width: 390.0, look: ThemeMode.dark, language: 'fr'),
  (width: 820.0, look: ThemeMode.light, language: 'de'),
  (width: 820.0, look: ThemeMode.dark, language: 'es'),
  (width: 1280.0, look: ThemeMode.light, language: 'it'),
  (width: 1280.0, look: ThemeMode.dark, language: 'en'),
];

/// The names of the services the business [key] gives as [offer].
Set<String> _servicesOf(
  DemoFixture fixture,
  DemoSpaceKey key,
  ServiceOffer offer,
) => {
  for (final s in fixture.space(key).money.services)
    if (s.session.offeredAs == offer) s.name,
};

/// The numbers of the invoices of the business [key].
Set<String> _invoicesOf(DemoFixture fixture, DemoSpaceKey key) => {
  for (final i in fixture.space(key).money.invoices) i.number,
};

/// What the records of an example are called in its business, one set for each kind its title names. A desk is drawn on the
/// plan and has no words of its own; [_freeDesks] finds it.
Future<List<Set<String>>> _promised(
  DemoExample example,
  DemoFixture fixture,
) async => switch (example) {
  DemoExample.coworking => const [],
  DemoExample.shop => [
    {
      for (final row in await DemoStocks.on(
        fixture,
      ).at(DemoSpaceKey.shop).ledger.onHand())
        row.itemName,
    },
  ],
  DemoExample.studio => [
    _servicesOf(fixture, DemoSpaceKey.studio, ServiceOffer.klass),
  ],
  DemoExample.pilates => [_invoicesOf(fixture, DemoSpaceKey.pilates)],
  DemoExample.practice => [
    _servicesOf(fixture, DemoSpaceKey.practice, ServiceOffer.appointment),
  ],
  // its overview asks about the payment of an invoice by the name of the customer
  DemoExample.consultancy => [
    {
      for (final i in fixture.space(DemoSpaceKey.freelancer).money.invoices)
        i.memberName,
    },
  ],
  DemoExample.personal => [
    {
      for (final key in DemoSpaceKey.values)
        ?fixture.workspaces.target(key.id)?.name,
    },
    {for (final key in DemoSpaceKey.values) ..._invoicesOf(fixture, key)},
  ],
};

/// The desks the plan says are free.
FinderBase<SemanticsNode> _freeDesks(
  DemoFixture fixture,
  AppLocalizations words,
) => find.semantics.byPredicate(
  (node) => fixture.floorPlan.seats.any(
    (s) => node.label == '${s.name} · ${words.a11ySeatFree}',
  ),
);

void main() {
  for (final example in DemoExample.values) {
    testWidgets(
      '${example.name}: the page shows what the title says, in every look',
      (tester) async {
        final handle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        tester.view.devicePixelRatio = 1;
        for (final (:width, :look, :language) in _looks) {
          final which =
              '${example.name}, ${width.toInt()} dp, ${look.name}, $language';
          tester.view.physicalSize = Size(width, 900);
          final journey = DemoJourney.start(
            persona: example.link.persona ?? DemoPersona.owner,
          );
          journey.fixture.prefs
            ..locale.languageCode = language
            ..theme.mode = look.name;
          journey.root
              .read(pendingDemoLinkProvider.notifier)
              .hold(example.link);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: UniqueKey(),
              container: journey.root,
              child: const DeskiloRoot(),
            ),
          );
          await demoOpened(tester);
          final app = tester.element(find.byType(DeskiloApp));
          expect(
            ProviderScope.containerOf(app)
                .read(currentWorkspaceProvider)
                .value
                ?.id,
            example.link.workspaceId,
            reason: which,
          );
          final page = tester.element(find.byType(Scaffold).last);
          expect(
            Theme.of(page).brightness,
            look == ThemeMode.dark ? Brightness.dark : Brightness.light,
            reason: which,
          );
          expect(
            Localizations.localeOf(page).languageCode,
            language,
            reason: which,
          );

          final words = lookupAppLocalizations(Locale(language));
          if (example == DemoExample.coworking) {
            expect(_freeDesks(journey.fixture, words), findsAny, reason: which);
          }
          final said = demoWordsShown();
          for (final names in await _promised(example, journey.fixture)) {
            expect(
              said.where((s) => names.any(s.contains)),
              isNotEmpty,
              reason: '$which: $said',
            );
          }
          expect(tester.takeException(), isNull, reason: which);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          journey.dispose();
        }
        handle.dispose();
      },
    );
  }
}
