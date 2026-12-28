// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator's national channels: a business that still issues without
// evidence is listed as such, recording asks for a reference and a day, and
// what is recorded names the issuer and the connection that were shown.
import 'package:deskilo/core/instance/national_channels.dart';
import 'package:deskilo/core/instance/national_channels_providers.dart';
import 'package:deskilo/features/auth/domain/second_factor.dart';
import 'package:deskilo/features/mcp/application/eligibility_review.dart';
import 'package:deskilo/features/mcp/domain/mcp_context.dart';
import 'package:deskilo/features/mcp/presentation/national_channels_sheet.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/mcp/providers/mcp_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _kept = NationalChannelIssuer(
  workspaceId: 'w1', country: 'IT', channel: 'it_sdi', name: 'Roma', vatId: 'IT01234567890',
  connection: 'c1', tested: true, state: NationalChannelState.keptOpen,
);

class _Channels implements NationalChannelAuthorisations {
  final recorded = <(NationalChannelIssuer, String, DateTime)>[];

  @override
  Future<List<NationalChannelIssuer>> issuers() async => const [
    _kept,
    NationalChannelIssuer(country: 'ES', channel: 'es_verifactu', name: 'Sevilla', state: NationalChannelState.waiting),
  ];

  @override
  Future<void> authorise(NationalChannelIssuer issuer, {required String reference, required DateTime authorisedOn}) async =>
      recorded.add((issuer, reference, authorisedOn));
}

/// An operator with an authenticator app whose session has no second factor
/// yet: the code 123456 is the right one.
class _Review extends Fake implements EligibilityReview {
  bool _verified = false;

  @override
  Future<SecondFactorState> secondFactor([McpScope? scope]) async =>
      SecondFactorState(aal2: _verified, verifiedTotpId: 'factor');

  @override
  Future<void> verify(String factorId, String code, [McpScope? scope]) async {
    if (code != '123456') throw StateError('wrong code');
    _verified = true;
  }
}

/// Opens the screen for that operator and presses "Record the authorisation".
Future<void> _askToRecord(WidgetTester tester) async {
  await pumpApp(tester, const NationalChannelsScreen(), overrides: [
    ...standardTestOverrides(),
    nationalChannelAuthorisationsProvider.overrideWithValue(_Channels()),
    verifiedEligibilityReviewProvider.overrideWith((ref) async => _Review()),
  ]);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('national-channel-record-w1')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without a second factor the form does not open', (tester) async {
    await _askToRecord(tester);
    expect(find.byKey(const ValueKey('national-channel-save')), findsNothing);
    Navigator.of(tester.element(find.byType(SecondFactorSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(SecondFactorSheet), findsNothing);
    expect(find.byKey(const ValueKey('national-channel-save')), findsNothing);
  });

  testWidgets('a wrong code opens nothing, the right one opens the form', (tester) async {
    await _askToRecord(tester);
    await tester.enterText(find.byKey(const ValueKey('mfa-code')), '000000');
    await tester.tap(find.byKey(const ValueKey('mfa-verify')));
    await tester.pumpAndSettle();
    expect(find.byType(SecondFactorSheet), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('mfa-code')), '123456');
    await tester.tap(find.byKey(const ValueKey('mfa-verify')));
    await tester.pumpAndSettle();
    expect(find.byType(SecondFactorSheet), findsNothing);
    expect(find.byKey(const ValueKey('national-channel-save')), findsOneWidget);
  });

  testWidgets('who issues without evidence is said, and only a connected issuer is recordable', (tester) async {
    await pumpApp(tester, const NationalChannelsScreen(), overrides: [
      ...standardTestOverrides(),
      nationalChannelAuthorisationsProvider.overrideWithValue(_Channels()),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('issued as before until'), findsOneWidget);
    expect(find.textContaining('No live invoice is issued until'), findsOneWidget);
    expect(find.text('Record the authorisation'), findsOneWidget);
    expect(find.byKey(const ValueKey('national-channel-record-w1')), findsOneWidget);
  });

  testWidgets('the form asks for the reference and the day, and records nothing without them', (tester) async {
    final channels = _Channels();
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showNationalChannelForm(
            context, issuer: _kept, channels: channels, today: DateTime(2026, 12, 22), onSaved: () {},
          ),
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('national-channel-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the reference.'), findsOneWidget);
    expect(find.text('Enter the day, today or earlier.'), findsOneWidget);
    expect(channels.recorded, isEmpty);
  });

  test('an unknown state promises nothing', () {
    expect(NationalChannelState.fromWire('soon'), NationalChannelState.waiting);
    expect(NationalChannelState.waiting.issues, isFalse);
  });
}
