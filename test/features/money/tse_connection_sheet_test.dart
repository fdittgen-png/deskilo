// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the owner connects the business's TSE on the till drawer: the TSS id and the three secrets, each kept on the
// server and never shown again; a malformed id or a missing secret is refused in the sheet; a blank secret on a made
// connection keeps the one set. Someone who manages the sites sees the status, and is told only the owner connects.
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_tse_connection.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/tse_connection.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _tss = '9b1c4a52-1d7e-4f43-8f0a-3c2d1e0f9a87';

/// The Demo connection that keeps what it was sent, to read that the secrets reached it.
class _Recording extends DemoTseConnection {
  Map<String, String>? sent;

  @override
  Future<TseStatus> connect(
    String workspaceId, {
    required String tssId,
    required TseEnvironment environment,
    required Map<String, String> secrets,
  }) {
    sent = secrets;
    return super.connect(
      workspaceId,
      tssId: tssId,
      environment: environment,
      secrets: secrets,
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  // below a large window the bar's doors are entries of one menu
  if (key == 'drawer-tse' &&
      find.byKey(const ValueKey('drawer-tse')).evaluate().isEmpty) {
    await _tap(tester, 'drawer-doors');
  }
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(EditableText),
    ),
    text,
  );
  await tester.pump();
}

Future<void> _open(
  WidgetTester tester,
  Size size,
  TseConnectionPort port, {
  required bool owns,
}) async {
  await pumpApp(
    tester,
    TillDrawerScreen(
      workspaceId: 'ws-1',
      currency: 'EUR',
      canManage: true,
      showTse: true,
      ownsTse: owns,
    ),
    size: size,
    overrides: [
      tillDrawerPortProvider.overrideWithValue(
        DemoTillDrawer()
          ..rules = () => const DrawerSettings(
            blindCount: true,
            byDenomination: false,
            paidOutLimitMinor: 0,
          ),
      ),
      drawerSettingsProvider.overrideWith(
        (ref) => const DrawerSettings(
          blindCount: true,
          byDenomination: false,
          paidOutLimitMinor: 0,
        ),
      ),
      purchasesProvider.overrideWith((ref, id) async => const []),
      tseConnectionPortProvider.overrideWithValue(port),
    ],
  );
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('${size.width.toInt()} wide', () {
      testWidgets(
        'the owner connects the TSE; a bad id and a missing secret are refused first',
        (tester) async {
          final port = _Recording();
          await _open(tester, size, port, owns: true);
          await _tap(tester, 'drawer-tse');
          expect(find.text(_en.tillTseNotConnected), findsOneWidget);

          await _type(tester, 'tse-tss-id', 'not-a-tss');
          await _tap(tester, 'tse-connect-submit');
          expect(find.text(_en.tillTseTssInvalid), findsOneWidget);
          expect(find.text(_en.tillTseSecretMissing), findsNWidgets(3));
          expect(
            port.sent,
            isNull,
            reason: 'nothing is sent while the sheet refuses',
          );

          await _type(tester, 'tse-tss-id', _tss);
          for (final k in TseSecret.values) {
            await _type(tester, 'tse-secret-${k.wire}', 'secret-${k.wire}');
          }
          await _tap(tester, 'tse-connect-submit');
          expect(port.sent, {
            for (final k in TseSecret.values) k.wire: 'secret-${k.wire}',
          });
          final status = await port.status('ws-1');
          expect(
            [status.connected, status.tssId, status.complete],
            [true, _tss, true],
          );
          expect(
            find.byKey(const ValueKey('tse-connect-submit')),
            findsNothing,
            reason: 'the sheet closed',
          );

          // opened again: the secrets are set, never shown; blank keeps them
          await _tap(tester, 'drawer-tse');
          expect(find.text(_en.tillTseSecretSet), findsNWidgets(3));
          expect(find.text('secret-api_key'), findsNothing);
          await _tap(tester, 'tse-connect-submit');
          expect((await port.status('ws-1')).complete, isTrue);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'who manages the sites but does not own the business sees the status and cannot connect',
        (tester) async {
          final port = _Recording();
          await _open(tester, size, port, owns: false);
          await _tap(tester, 'drawer-tse');
          // #4630 -- the status and who connects, at once: no field, no Connect
          expect(find.byKey(const ValueKey('tse-status')), findsOneWidget);
          expect(find.text(_en.tillTseOwnerOnly), findsOneWidget);
          expect(find.byKey(const ValueKey('tse-tss-id')), findsNothing);
          expect(find.byKey(const ValueKey('tse-connect-submit')), findsNothing);
          await _tap(tester, 'tse-close');
          expect(find.byKey(const ValueKey('tse-status')), findsNothing);
          expect(port.sent, isNull);
          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
