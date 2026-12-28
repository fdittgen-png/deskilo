// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The third tab of the operator's Diagnostics page: how many businesses the server holds of how many it takes, the size of the
// database, the people and the largest tables, at a phone, a tablet and a desk window. The operator changes the number and
// closes the server after the second factor; what the server does not accept is said at the field, and a change that fails
// keeps the form. A server that does not know the figures says so. The two notices to the operator are in words.
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/features/mcp/domain/mcp_onboarding.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_businesses.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_console_sections.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/workspace/domain/instance_capacity.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Figures with [businesses] of [limit]; the tables are two, to read their sizes.
InstanceCapacity _figures({int businesses = 12, int limit = 50, bool takesNew = true}) => InstanceCapacity(
  businesses: businesses,
  limit: limit,
  limitMin: 1,
  limitMax: 500,
  takesNew: takesNew,
  databaseBytes: 1288490189,
  people: 1684,
  tables: const [(name: 'ledger_entries', bytes: 100663296), (name: 'setting_values', bytes: 655360)],
);

/// A server whose changes fail as long as [down] is set, and that keeps what was sent.
class _Server extends FakeInstanceRepository {
  bool down = false;
  final sent = <({int limit, bool takesNew})>[];

  @override
  Future<InstanceCapacity?> setCapacity({required int limit, required bool takesNew}) {
    if (down) throw StateError('no answer');
    sent.add((limit: limit, takesNew: takesNew));
    return super.setCapacity(limit: limit, takesNew: takesNew);
  }
}

/// Presses [target] and lets the page settle.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target); // the bar of the tabs scrolls on a phone
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the tab on [server] at [size]; [aal2]: the session holds the second factor already.
Future<void> _open(WidgetTester tester, FakeInstanceRepository server,
    {Size size = const Size(390, 844), Locale locale = const Locale('en'), bool aal2 = true}) async {
  await pumpApp(tester, const DiagnosticsScreen(), size: size, locale: locale,
      overrides: [
        ...standardTestOverrides(instance: server, pinFormats: false,
            secondFactor: FakeSecondFactorRepository(aal2: aal2, verifiedTotpId: 'factor')),
        ...formatPinOverrides(locale: locale.languageCode == 'de' ? 'de_DE' : 'en_GB'),
      ]);
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('diagnostics-tab-businesses')));
}

/// Opens the form of the number.
Future<void> _change(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('instance-capacity-change')));
}

final _limit = find.byKey(const ValueKey('instance-capacity-limit'));
final _save = find.byKey(const ValueKey('instance-capacity-save'));

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px: how full, how large, how many people and the largest tables', (tester) async {
      await _open(tester, _Server()..room = _figures(), size: Size(width, 900));
      expect(find.text('12 of 50 businesses'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('instance-capacity-bar'))).value, closeTo(0.24, 0.001));
      expect(find.text(en.instanceBusinessesOpen), findsOneWidget);
      expect(find.text('1.2 GB'), findsOneWidget);
      expect(find.text('1,684'), findsOneWidget);
      expect(find.text('ledger_entries'), findsOneWidget);
      expect(find.text('96 MB'), findsOneWidget);
      expect(find.text('640 kB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('numbers stand as the reader writes them', (tester) async {
    await _open(tester, _Server()..room = _figures(), locale: const Locale('de'));
    expect(find.text('12 von 50 Betrieben'), findsOneWidget);
    expect(find.text('1,2 GB'), findsOneWidget);
    expect(find.text('1.684'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full, over the number, and closed are said', (tester) async {
    final server = _Server()..room = _figures(limit: 10);
    await _open(tester, server);
    expect(find.text('12 of 10 businesses'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('instance-capacity-bar'))).value, 1);
    expect(find.text(en.instanceBusinessesFull), findsOneWidget);
    await _change(tester);
    await _tap(tester, find.byType(Switch));
    await _tap(tester, _save);
    expect(find.text(en.instanceBusinessesClosed), findsOneWidget);
  });

  testWidgets('the operator changes the number and closes the server; the page shows it', (tester) async {
    final server = _Server()..room = _figures();
    await _open(tester, server);
    await _change(tester);
    expect(find.byType(InstanceCapacityForm), findsOneWidget);
    expect(tester.widget<EditableText>(find.descendant(of: _limit, matching: find.byType(EditableText))).controller.text, '50');
    await tester.enterText(_limit, '8');
    await _tap(tester, find.byType(Switch));
    await _tap(tester, _save);
    expect(server.sent, [(limit: 8, takesNew: false)]);
    expect(_save, findsNothing);
    expect(find.text('12 of 8 businesses'), findsOneWidget, reason: 'a number below what is there is taken');
  });

  testWidgets('a number the server does not accept is said at the field, and nothing is sent', (tester) async {
    final server = _Server()..room = _figures();
    await _open(tester, server);
    await _change(tester);
    for (final typed in ['0', '501', '']) {
      await tester.enterText(_limit, typed);
      await _tap(tester, _save);
      expect(find.text(en.instanceCapacityLimitWrong(1, 500)), findsWidgets, reason: 'typed "$typed"');
    }
    expect(server.sent, isEmpty);
  });

  testWidgets('a change that fails keeps the form and what was typed, and is sent again', (tester) async {
    final server = _Server()
      ..room = _figures()
      ..down = true;
    await _open(tester, server);
    await _change(tester);
    await tester.enterText(_limit, '60');
    await _tap(tester, _save);
    expect(find.text(en.instanceCapacityNotSaved), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    server.down = false;
    await _tap(tester, _save);
    expect(server.sent, [(limit: 60, takesNew: true)]);
    expect(find.text('12 of 60 businesses'), findsOneWidget);
  });

  testWidgets('without the second factor it is asked for first, and leaving it opens no form', (tester) async {
    await _open(tester, _Server()..room = _figures(), aal2: false);
    await _change(tester);
    expect(find.byType(SecondFactorSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(SecondFactorSheet))).pop();
    await tester.pumpAndSettle();
    expect(_save, findsNothing);

    await _change(tester);
    await tester.enterText(find.descendant(of: find.byType(SecondFactorSheet), matching: find.byType(TextField)), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_save, findsOneWidget, reason: 'the right code opens the form');
  });

  testWidgets('a server that does not know the figures says so', (tester) async {
    await _open(tester, _Server()..room = null);
    expect(find.text(en.instanceCapacityUnknown), findsOneWidget);
    expect(find.byKey(const ValueKey('instance-capacity-change')), findsNothing);
  });

  test('the answer of the server, read; a figure that is missing is an error', () {
    final answer = {
      'businesses': 12, 'limit': 50, 'limit_min': 1, 'limit_max': 500, 'new_businesses': 'closed',
      'database_bytes': 1288490189, 'people': 3, 'tables': [{'name': 'events', 'bytes': 8192}],
    };
    final read = InstanceCapacity.fromJson(answer);
    expect((read.businesses, read.limit, read.takesNew, read.isFull, read.tables.single.name), (12, 50, false, false, 'events'));
    expect(() => InstanceCapacity.fromJson({...answer}..remove('people')), throwsA(anything));
  });

  testWidgets('the notices to the operator are in words, with the figures of that moment', (tester) async {
    InstanceNotice notice(String kind, Map<String, dynamic> payload) =>
        InstanceNotice(id: kind, kind: kind, subject: '50 businesses: full', payload: payload);
    await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: InstanceNoticesBanner(
      notices: InstanceNotices(unread: 3, notices: [
        notice('instance_businesses_nearly_full', const {'businesses': 40, 'limit': 50}),
        notice('instance_businesses_full', const {'businesses': 50, 'limit': 50}),
      ]),
      onMarkAllRead: () {},
    ))));
    await tester.pumpAndSettle();
    expect(find.text(en.instanceNoticeNearlyFull(40, 50)), findsOneWidget);
    expect(find.text(en.instanceNoticeFull(50, 50)), findsOneWidget);
  });
}
