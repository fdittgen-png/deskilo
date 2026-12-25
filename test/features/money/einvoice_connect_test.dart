// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a French business connects its platform: SUPER PDP with two fields, any other platform of the standard interface
// with four, each stored access opened as what it is, and every refusal in words. On a phone and on a wide screen.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _superPdpBase = 'https://api.superpdp.tech/afnor-flow';
const _superPdpToken = 'https://api.superpdp.tech/oauth2/token';

/// The field, the choice or the button under [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// Opens the platform's page over what [money] holds, on a screen [width] wide; the links opened land in [opened].
Future<void> _open(WidgetTester tester, DemoMoney money, double width, {List<Uri>? opened}) async {
  await tester.binding.setSurfaceSize(Size(width, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        if (opened != null)
          linkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/einvoice-config'));
  await tester.pumpAndSettle();
}

/// Picks the entry reading [text] in the choice under [key].
Future<void> _pick(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_by(key));
  await tester.tap(_by(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// Presses the page's save button.
Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(_by('einvoice-save'));
  await tester.tap(_by('einvoice-save'));
  await tester.pumpAndSettle();
}

/// What is stored of a French platform at [base].
Map<String, String> _stored(String base, String token) => {
  'provider': 'fr_pa',
  'base_url': base,
  'token_url': token,
  'client_id': 'client-1',
  'client_secret': 'kept-secret',
};

void main() {
  for (final width in const [390.0, 1440.0]) {
    group('at ${width.toInt()} px', () {
      testWidgets('SUPER PDP asks two fields, says its steps and its price before the link', (tester) async {
        final money = DemoMoney();
        final opened = <Uri>[];
        await _open(tester, money, width, opened: opened);
        await _pick(tester, 'einvoice-provider', 'French accredited platform (PA)');

        expect(find.text('SUPER PDP'), findsOneWidget);
        expect(_by('einvoice-provider-client_id'), findsOneWidget);
        expect(_by('einvoice-provider-client_secret'), findsOneWidget);
        expect(_by('einvoice-provider-base_url'), findsNothing);
        expect(_by('einvoice-provider-token_url'), findsNothing);
        expect(_by('einvoice-provider-client_secret_uat'), findsNothing);
        for (final step in const [1, 2, 3]) {
          expect(_by('french-platform-step-$step'), findsOneWidget);
        }
        final price = tester.widget<Text>(_by('french-platform-price')).data!;
        expect(price, allOf(contains('0.01'), contains('10.00'), contains('2.00'), contains('2026')));
        expect(
          tester.getTopLeft(_by('french-platform-price')).dy,
          lessThan(tester.getTopLeft(_by('french-platform-open')).dy),
        );
        await tester.tap(_by('french-platform-open'));
        expect(opened.single.host, 'www.superpdp.tech');

        await tester.enterText(_by('einvoice-provider-client_id'), 'client-1');
        await tester.enterText(_by('einvoice-provider-client_secret'), 'secret-1');
        await _save(tester);
        expect(find.text('Platform saved.'), findsOneWidget);
        expect(money.einvoiceConfig, {
          'provider': 'fr_pa',
          'base_url': _superPdpBase,
          'token_url': _superPdpToken,
          'client_id': 'client-1',
          'client_secret': 'secret-1',
        });
        expect(tester.takeException(), isNull);
      });

      testWidgets('another platform asks four fields and is not saved without its addresses', (tester) async {
        final money = DemoMoney();
        await _open(tester, money, width);
        await _pick(tester, 'einvoice-provider', 'French accredited platform (PA)');
        await _pick(tester, 'einvoice-french-platform', 'Another platform with the standard interface');

        for (final field in const ['base_url', 'token_url', 'client_id', 'client_secret']) {
          expect(_by('einvoice-provider-$field'), findsOneWidget, reason: field);
        }
        expect(_by('french-platform-price'), findsNothing);
        await _save(tester);
        expect(money.einvoiceConfig, isEmpty);
        expect(find.textContaining('Enter the address'), findsWidgets);

        await tester.enterText(_by('einvoice-provider-base_url'), 'https://pa.example.test/flow');
        await tester.enterText(_by('einvoice-provider-token_url'), 'https://pa.example.test/token');
        await _save(tester);
        expect(money.einvoiceConfig['base_url'], 'https://pa.example.test/flow');
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('an access stored at another address opens with its four fields', (tester) async {
    final money = DemoMoney()
      ..einvoiceConfig.addAll(_stored('https://pa.example.test/flow', 'https://pa.example.test/token'));
    await _open(tester, money, 390);
    expect(find.text('Another platform with the standard interface'), findsOneWidget);
    expect(find.text('https://pa.example.test/flow'), findsOneWidget);
    expect(find.text('kept-secret'), findsNothing);
  });

  testWidgets('an access stored at SUPER PDP opens with two fields and keeps its secret when it is saved again', (tester) async {
    // the same address in another spelling: sent changed, it would end the stored secret
    final money = DemoMoney()..einvoiceConfig.addAll(_stored('$_superPdpBase/', _superPdpToken));
    await _open(tester, money, 390);
    expect(_by('einvoice-provider-base_url'), findsNothing);
    expect(find.text('client-1'), findsOneWidget);
    expect(find.text('kept-secret'), findsNothing);
    expect(find.text('Set — leave blank to keep it.'), findsOneWidget);

    await tester.enterText(_by('einvoice-provider-client_id'), 'client-2');
    await _save(tester);
    expect(money.einvoiceConfig, {..._stored('$_superPdpBase/', _superPdpToken), 'client_id': 'client-2'});
  });

  testWidgets('on the way to another platform the secret is asked again, and back it is not', (tester) async {
    final money = DemoMoney()..einvoiceConfig.addAll(_stored(_superPdpBase, _superPdpToken));
    await _open(tester, money, 390);
    await _pick(tester, 'einvoice-french-platform', 'Another platform with the standard interface');
    expect(find.text(_superPdpBase), findsNothing);
    expect(find.text('Set — leave blank to keep it.'), findsNothing);
    await tester.enterText(_by('einvoice-provider-base_url'), 'https://pa.example.test/flow');
    await tester.enterText(_by('einvoice-provider-token_url'), 'https://pa.example.test/token');
    await _save(tester);
    expect(find.textContaining('Enter the client secret again'), findsWidgets);
    expect(money.einvoiceConfig['base_url'], _superPdpBase, reason: 'nothing was saved');

    await _pick(tester, 'einvoice-french-platform', 'SUPER PDP');
    await _save(tester);
    expect(money.einvoiceConfig, _stored(_superPdpBase, _superPdpToken));
  });

  testWidgets('an account that serves another business is refused in words', (tester) async {
    final money = DemoMoney();
    money.eInvoices.credentialsRefusal =
        const PostgrestException(message: 'taken', code: DkCode.dki15, details: 'account_taken');
    await _open(tester, money, 390);
    await _pick(tester, 'einvoice-provider', 'French accredited platform (PA)');
    await _save(tester);
    final said = lookupAppLocalizations(const Locale('en')).refusalEinvoiceAccountTaken;
    expect(find.text(said), findsOneWidget);
    expect(find.text('Platform saved.'), findsNothing);
  });

  test('each reason receiving cannot be turned on has its own sentence, in five languages', () {
    registerMoneyRefusals();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final said = {
        for (final detail in const ['feature_off', 'provider', 'incomplete', 'a newer reason'])
          knownRefusalText(l10n, PostgrestException(message: 'no', code: DkCode.dki14, details: detail)),
      };
      expect(said, hasLength(4), reason: '$locale');
      expect(said, isNot(contains(null)));
    }
  });
}
