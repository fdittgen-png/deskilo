// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator of the server loads the file of a scenario, shows a made-up business to visitors after reading what that means, sees
// why one stays closed, takes one away and reads how many came. What the server refuses is said, and a server that does not know
// any of this shows nothing.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_shown_businesses.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _smithy = '7a1c4e90-3d52-4b8f-a6e1-08c5d2f79b34';
const _inn = 'c25f0b6d-91e7-4f3a-8d04-5b7e6a1c92f8';
const _mill = 'e8b36d17-6c04-4a95-b2f0-4d9a7c31e560';
const _island = 'docs/examples/island-harbour.scenario.json';

/// A server that refuses the next act with [refusal] and tells the list only to a session with the second factor.
class _Server extends FakeInstanceRepository {
  PostgrestException? refusal;
  bool aal2 = true;

  @override
  Future<ShownBusinesses?> shownBusinesses() async {
    if (!aal2 && examples != null) throw const PostgrestException(message: 'confirm with your second factor first', code: PgCode.raiseException);
    return super.shownBusinesses();
  }

  @override
  Future<void> saveLookScenario(Map<String, Object?> file) async => refusal == null ? super.saveLookScenario(file) : throw refusal!;

  @override
  Future<void> showBusiness(String id, String scenario) async => refusal == null ? super.showBusiness(id, scenario) : throw refusal!;

  @override
  Future<void> hideBusiness(String id) async => refusal == null ? super.hideBusiness(id) : throw refusal!;
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the tab on [server]; the picker hands over [file]; [filmed]: the app is being recorded.
Future<void> _open(WidgetTester tester, _Server server,
    {Size size = const Size(390, 844), double? textScale, Locale? locale, bool filmed = false, String? file}) async {
  await pumpApp(tester, const DiagnosticsScreen(), size: size, locale: locale, textScale: textScale, overrides: [
    ...standardTestOverrides(
      instance: server,
      secondFactor: FakeSecondFactorRepository(aal2: server.aal2, verifiedTotpId: 'factor'),
    ),
    if (filmed) recordingPrivacyProvider.overrideWithValue(true),
    filePickerProvider.overrideWithValue(
      (_) async => file == null ? null : XFile.fromData(Uint8List.fromList(utf8.encode(file)), name: 'scenario.json'),
    ),
  ]);
  await tester.pumpAndSettle();
  await _tap(tester, 'diagnostics-tab-businesses');
}

void main() {
  final l10n = AppLocalizationsEn();

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(768, 1024), 1.0), (Size(1440, 900), 1.0), (Size(320, 640), 2.0)]) {
    testWidgets('a business is shown and another taken away at ${size.width.round()} px, text $scale', (tester) async {
      final server = _Server();
      await _open(tester, server, size: size, textScale: scale, locale: const Locale('en'));
      expect(find.text(l10n.shownBusinessDays('Jan 1, 2026', 'Jun 30, 2026', 2, 3)), findsOneWidget);
      expect(find.text(l10n.shownBusinessEyesBoth('Mette Holm', 'Jonas Lund')), findsOneWidget);
      expect(find.text(l10n.shownBusinessEyesOwner('Karen Dahl')), findsOneWidget);
      expect(find.text(l10n.shownBusinessWaits('Møllen')), findsOneWidget);
      expect(find.textContaining('14 visitors, 17 visits'), findsOneWidget);
      expect(find.textContaining('1 visitor, 1 visit'), findsOneWidget);

      await _tap(tester, 'shown-business-show-$_mill');
      expect(find.text(l10n.shownBusinessAsk('Møllen')), findsOneWidget);
      expect(find.text(l10n.shownBusinessWhich), findsNothing);
      await _tap(tester, 'shown-business-confirm');
      expect(server.examples!.shown.map((b) => b.open), everyElement(isTrue));
      expect(find.text(l10n.shownBusinessWaits('Møllen')), findsNothing);
      expect(find.text(l10n.shownBusinessCouldBeNone), findsOneWidget);

      await _tap(tester, 'shown-business-hide-$_smithy');
      expect(find.byKey(const ValueKey('shown-business-$_smithy')), findsNothing);
      expect(find.byKey(const ValueKey('shown-business-show-$_smithy')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('leaving the question shows nothing', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _tap(tester, 'shown-business-show-$_mill');
    await _tap(tester, 'shown-business-cancel');
    expect(server.examples!.shown, hasLength(2));
  });

  testWidgets('the file of a scenario is loaded, and a business it names too is asked for its scenario', (tester) async {
    final server = _Server();
    final again = {...jsonDecode(File(_island).readAsStringSync()) as Map<String, Object?>};
    again['businesses'] = [...again['businesses']! as List, {'name': 'Møllen', 'about': {'en': 'Grinds.'}}];
    await _open(tester, server, locale: const Locale('de'), file: jsonEncode(again));
    expect(find.text('Ein Inselhafen'), findsNothing);
    await _tap(tester, 'shown-business-load');
    expect(find.text('Ein Inselhafen'), findsOneWidget);

    await _tap(tester, 'shown-business-show-$_mill');
    await _tap(tester, 'shown-business-in-village-by-the-fjord');
    await _tap(tester, 'shown-business-confirm');
    expect(server.examples!.shown.last.scenario, 'village-by-the-fjord');
  });

  testWidgets('the question fits a narrow screen with large text and asks which scenario', (tester) async {
    await _open(tester, _Server(), size: const Size(320, 640), textScale: 2);
    final two = [
      for (final key in ['one', 'two'])
        LookScenario(key: key, names: {'en': 'Scenario $key'}, firstDay: '', lastDay: '', businesses: const []),
    ];
    final answer = showShowBusiness(tester.element(find.byType(ShownBusinessesSection)), 'Møllen', two);
    await tester.pumpAndSettle();
    await _tap(tester, 'shown-business-in-two');
    expect(tester.takeException(), isNull);
    await _tap(tester, 'shown-business-confirm');
    expect(await answer, 'two');
  });

  testWidgets('choosing no file says nothing', (tester) async {
    await _open(tester, _Server());
    await _tap(tester, 'shown-business-load');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a file that is none is said', (tester) async {
    final server = _Server();
    await _open(tester, server, file: 'no object');
    await _tap(tester, 'shown-business-load');
    expect(find.text(l10n.refusalLookFileFormat), findsOneWidget);
    expect(server.examples!.scenarios, hasLength(1));
  });

  testWidgets('a file the server refuses is said with the part that is wrong', (tester) async {
    final server = _Server()
      ..refusal = const PostgrestException(message: 'no', code: DkCode.dkr37, details: '{"reason": "scenario", "part": "country"}');
    await _open(tester, server, file: '{}');
    await _tap(tester, 'shown-business-load');
    expect(find.text(l10n.refusalLookFileCountry), findsOneWidget);
    expect(server.examples!.scenarios, hasLength(1));
  });

  testWidgets('a business the server does not show is said with the reason, and nothing changes', (tester) async {
    final server = _Server()..refusal = const PostgrestException(message: 'no', code: DkCode.dkr37, details: '{"reason": "nobody_lends"}');
    await _open(tester, server);
    await _tap(tester, 'shown-business-show-$_mill');
    await _tap(tester, 'shown-business-confirm');
    expect(find.text(l10n.refusalLookNobodyLends), findsOneWidget);
    expect(server.examples!.couldBe, hasLength(1));
  });

  testWidgets('without the second factor nothing is told, and the way to it asks for the code', (tester) async {
    await _open(tester, _Server()..aal2 = false);
    expect(find.text('Smedjen'), findsNothing);
    expect(find.byKey(const ValueKey('shown-business-load')), findsNothing);
    await _tap(tester, 'shown-businesses-show');
    expect(find.byType(SecondFactorSheet), findsOneWidget);
  });

  testWidgets('a server that does not know the examples shows no section', (tester) async {
    await _open(tester, _Server()..examples = null);
    expect(find.byKey(const ValueKey('businesses-at-rest')), findsOneWidget);
    expect(find.text(l10n.shownBusinessTitle), findsNothing);
  });

  testWidgets('without a scenario the page says what one is; without visitors, that nobody came', (tester) async {
    await _open(tester, _Server()..examples = const ShownBusinesses());
    expect(find.text(l10n.shownBusinessNoScenario), findsOneWidget);
    expect(find.text(l10n.shownBusinessCouldBe), findsNothing);
    final scenarios = [LookScenario.fromJson(jsonDecode(File(_island).readAsStringSync()))];
    await _open(
      tester,
      _Server()..examples = ShownBusinesses(scenarios: scenarios, couldBe: [ShownBusinesses.showable(_mill, 'Møllen', scenarios)]),
    );
    expect(find.text(l10n.shownBusinessNotNamed), findsOneWidget);
    expect(find.text(l10n.shownBusinessCameNobody), findsOneWidget);
  });

  testWidgets('while the app is filmed no name of a business or a person is shown, and showing one still works', (tester) async {
    final server = _Server();
    await _open(tester, server, filmed: true);
    for (final name in ['Smedjen', 'Kroen', 'Møllen', 'Mette Holm', 'Jonas Lund', 'Karen Dahl']) {
      expect(find.textContaining(name), findsNothing, reason: name);
    }
    await _tap(tester, 'shown-business-show-$_mill');
    await _tap(tester, 'shown-business-confirm');
    expect(server.examples!.couldBe, isEmpty);
  });

  test('each example file has its words in the five languages, and businesses of different names', () {
    for (final file in Directory('docs/examples').listSync().whereType<File>()) {
      final scenario = lookScenarioIn(file.readAsStringSync())!;
      final businesses = [for (final b in scenario['businesses']! as List<Object?>) b! as Map<String, Object?>];
      expect(scenario['format'], 'deskilo.scenario', reason: file.path);
      for (final words in [scenario['name'], scenario['about'], for (final b in businesses) b['about']]) {
        expect((words! as Map<String, Object?>).keys, unorderedEquals(['en', 'de', 'fr', 'es', 'it']), reason: file.path);
      }
      expect({for (final b in businesses) b['name']}, hasLength(businesses.length), reason: file.path);
    }
  });

  test('the answer of the server is read as it is sent', () {
    final answer = jsonDecode('''
      {"scenarios": [${File(_island).readAsStringSync()}],
       "shown": [{"business_id": "$_inn", "name": "Fyrets Gæstehus", "scenario": "island-harbour", "since": "2027-01-02T09:00:00Z",
                  "open": false, "owner": "Ida", "member": null, "waits_for": ["Kajens Bageri"]}],
       "could_be": [{"business_id": "$_mill", "name": "Kajens Bageri"}, {"business_id": "$_smithy", "name": "Elsewhere"}],
       "days": [{"day": "2027-01-03", "visitors": 2, "visits": 5}]}''');
    final now = ShownBusinesses.fromJson(answer);
    expect((now.scenarios.single.businesses.length, now.scenarios.single.nameIn('pt')), (4, 'An island harbour'));
    expect((now.shown.single.open, now.shown.single.member), (false, null));
    expect(now.shown.single.waitsFor, ['Kajens Bageri']);
    expect([for (final b in now.couldBe) b.scenarios], [['island-harbour'], isEmpty]);
    expect(now.days.single, (day: '2027-01-03', visitors: 2, visits: 5));
  });
}
