// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentence for associations names a provision with conditions. The page of the legal identity therefore says whom it holds
// for and what an association chooses that it does not hold for; nobody else reads that.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/presentation/screens/legal_identity_screen.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

const _sentence = 'Exonération de TVA, art. 261, 7-1° du CGI';
const _holds = ValueKey('legal-identity-association-holds');
final _en = AppLocalizationsEn();

/// Opens the page for a business in [country] under [regime], stored as [kind], with [reason] as its own text, on [day].
Future<void> _open(
  WidgetTester tester, {
  String country = 'FR',
  String regime = 'not_subject',
  String kind = 'association',
  String reason = '',
  DateTime? day,
}) async {
  final repo = FakeWorkspaceRepository.withWorkspace(countryCode: country);
  repo.workspaces[0] = repo.workspaces.first.copyWith(
    vatRegime: regime,
    taxExemptionReason: reason,
    invoiceLegal: {if (kind.isNotEmpty) 'seller_kind': kind},
  );
  final clock = FixedClock(day ?? DateTime.utc(2027, 1, 15, 12));
  await pumpApp(
    tester,
    const LegalIdentityScreen(),
    size: const Size(1024, 1600),
    overrides: [...standardTestOverrides(workspace: repo, clock: clock), testReadyWorkspaceContext()],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a French association reads its sentence, whom it holds for and the other answer', (tester) async {
    await _open(tester);
    expect(find.text(_en.vatAnswerPrints(_sentence)), findsOneWidget);
    final said = tester.widget<Text>(find.byKey(_holds)).data;
    expect(said, _en.vatAnswerAssociationHolds(_en.vatAnswerSmall));
    expect(said, allOf(contains('to its members'), contains(_en.vatAnswerSmall)));

    await tester.tap(find.byKey(const ValueKey('legal-identity-regime-exempt')));
    await tester.pumpAndSettle();
    expect(find.textContaining('art. 293 B du CGI'), findsOneWidget, reason: 'the answer it names is there to choose');
    expect(find.byKey(_holds), findsNothing);
  });

  testWidgets('a text of its own takes the place of both', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey('legal-identity-other-text')));
    await tester.pumpAndSettle();
    expect(find.byKey(_holds), findsNothing);
  });

  for (final (who, open) in [
    ('a company', (WidgetTester t) => _open(t, kind: '')),
    ('an association with a stored text of its own', (WidgetTester t) => _open(t, reason: 'Exonéré')),
    ('an association under the small-business scheme', (WidgetTester t) => _open(t, regime: 'exempt')),
    ('an association of a country without such a sentence', (WidgetTester t) => _open(t, country: 'DE')),
    ('an association before the sentence begins', (WidgetTester t) => _open(t, day: DateTime.utc(2027, 1, 14, 12))),
  ]) {
    testWidgets('$who does not read it', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('legal-identity-regime-field')), findsOneWidget);
      expect(find.byKey(_holds), findsNothing);
    });
  }
}
