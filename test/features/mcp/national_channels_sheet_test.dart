// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator's national channels: a business that still issues without
// evidence is listed as such, recording asks for a reference and a day, and
// what is recorded names the issuer and the connection that were shown.
import 'package:deskilo/core/instance/national_channels.dart';
import 'package:deskilo/core/instance/national_channels_providers.dart';
import 'package:deskilo/features/mcp/presentation/national_channels_sheet.dart';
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

void main() {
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
