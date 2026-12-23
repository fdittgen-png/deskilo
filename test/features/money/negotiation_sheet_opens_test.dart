// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price negotiation opens on the tap, before anything is read: its title and quiet lines stand at once, a second tap
// opens and reads nothing more, a read that fails says so inside the sheet with Try again, and a sheet closed while it
// reads leaves nothing behind.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/money/presentation/widgets/price_negotiation_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _slow = Duration(seconds: 10);
const _member = 'member-2';

/// Counts the reads of the services, answers them after [_slow], and stops them at the time limit while [stopped].
class _Services {
  int calls = 0;
  bool stopped = false;

  Future<void> read() async {
    calls++;
    await Future<void>.delayed(_slow);
    if (stopped) throw const PostgrestException(message: 'canceling statement', code: PgCode.queryCanceled);
  }
}

Future<void> _page(WidgetTester tester, _Services services) async {
  tester.view.physicalSize = const Size(800, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(money: DemoMoney()),
        servicesProvider.overrideWith((ref) async {
          await services.read();
          return const [];
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () => showPriceNegotiationSheet(
              context,
              ref,
              member: (id: _member, name: 'Ana'),
              waitingDeal: (_) => const SizedBox.shrink(),
              currency: moneyFormat('EUR', locale: 'en_GB'),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
}

final _title = find.text('${_en.negotiationProposeTitle} · Ana');
final _form = find.byKey(const ValueKey('negotiation-fee'));

Future<void> _answer(WidgetTester tester) async {
  await tester.pump(_slow);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the sheet stands in the first frame after the tap, and its form takes the place of the lines', (tester) async {
    await _page(tester, _Services());
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(_title, findsOneWidget);
    expect(_form, findsNothing, reason: 'nothing to type before the deal is read');
    await _answer(tester);
    expect(_title, findsOneWidget);
    expect(_form, findsOneWidget);
  });

  testWidgets('two quick taps open one sheet and send each read once', (tester) async {
    final services = _Services();
    await _page(tester, services);
    await tester.tap(find.text('go'));
    await tester.tap(find.text('go'));
    await tester.pump();
    await _answer(tester);
    expect(_title, findsOneWidget);
    expect(services.calls, 1);
  });

  testWidgets('a read stopped at the time limit says so in the sheet, and Try again reads it again', (tester) async {
    final services = _Services()..stopped = true;
    await _page(tester, services);
    await tester.tap(find.text('go'));
    await tester.pump();
    await _answer(tester);
    expect(_title, findsOneWidget);
    expect(find.text(_en.readStateTooLong), findsOneWidget);
    services.stopped = false;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pump();
    await _answer(tester);
    expect(_form, findsOneWidget);
    expect(services.calls, 2);
  });

  testWidgets('closed while it reads, nothing comes back', (tester) async {
    await _page(tester, _Services());
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    Navigator.of(tester.element(_title)).pop();
    await tester.pump();
    await _answer(tester);
    expect(_title, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
