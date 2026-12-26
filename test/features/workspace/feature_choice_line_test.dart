// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The detail of a function says who chose its switch: one line for each way a switch is set, and no line where nothing is
// known of it, where the server keeps no record yet, or where the record could not be read.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/workspace/data/supabase_feature_choices.dart';
import 'package:deskilo/features/workspace/domain/feature_choice.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_choice_words.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_detail_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import '../../helpers/in_memory_feature_choices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _feature = WorkspaceFeature.spaceQrCodes;

/// Shortly before midnight in Paris: the day of the business, not the one of UTC, stands in the line.
final _at = DateTime.utc(2026, 12, 2, 23, 30);

final _line = find.byKey(const ValueKey('feature-detail-choice'));

/// What the reader of the app makes of a server that answers [body] with [status].
Future<Map<WorkspaceFeature, FeatureChoice>> _answered(Object body, {int status = 200}) async {
  final client = SupabaseClient(
    'https://canonical.example',
    'test-key',
    httpClient: MockClient(
      (request) async => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      ),
    ),
  );
  try {
    return await SupabaseFeatureChoices(client).choices('ws-1');
  } finally {
    await client.dispose();
  }
}

/// A row of the server for [_feature], with what [more] says of its source.
Map<String, Object?> _row(Map<String, Object?> more, {bool on = true, String key = 'spaceQrCodes'}) =>
    {'key': key, 'on': on, 'at': _at.toIso8601String(), ...more};

/// Opens the detail of [_feature], switched [on], over what [choices] answers.
Future<void> _open(
  WidgetTester tester,
  FeatureChoicesReader choices, {
  bool on = true,
  Size size = const Size(390, 844),
  Locale? locale,
  double? textScale,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showFeatureDetailSheet(
            context,
            feature: _feature,
            raw: on ? {_feature} : const {},
            onChange: (_) {},
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    locale: locale ?? const Locale('en'),
    textScale: textScale,
    overrides: standardTestOverrides(featureChoices: choices),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The line as it is shown.
String _shown(WidgetTester tester) => tester.widget<Text>(_line).data!;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WorkspaceTime.install('Europe/Paris');
  });
  tearDown(WorkspaceTime.reset);

  // what the server writes of each way, with the line for a switch that is on and for one that is off
  const ways = <(Map<String, Object?>, String, String)>[
    ({'source': 'by_hand'}, 'Switched on by hand on Dec 3, 2026', 'Switched off by hand on Dec 3, 2026'),
    (
      {'source': 'by_hand', 'by': 'Ana Costa'},
      'Switched on by hand on Dec 3, 2026, by Ana Costa',
      'Switched off by hand on Dec 3, 2026, by Ana Costa',
    ),
    (
      {'source': 'by_hand', 'place': 'public_page'},
      'Switched on by hand on the page “Public profile” on Dec 3, 2026',
      'Switched off by hand on the page “Public profile” on Dec 3, 2026',
    ),
    (
      {'source': 'by_hand', 'place': 'assistant_access', 'by': 'Ana Costa'},
      'Switched on by hand on the page of the assistants’ access on Dec 3, 2026, by Ana Costa',
      'Switched off by hand on the page of the assistants’ access on Dec 3, 2026, by Ana Costa',
    ),
    (
      {'source': 'by_hand', 'place': 'a page of a newer server'},
      'Switched on by hand on Dec 3, 2026',
      'Switched off by hand on Dec 3, 2026',
    ),
    (
      {'source': 'business_kind', 'kind': 'salon', 'version': 3},
      'Came with the kind of business Salon on Dec 3, 2026',
      'Switched off with the kind of business Salon on Dec 3, 2026',
    ),
    ({'source': 'setup'}, 'Switched on with the setup on Dec 3, 2026', 'Switched off with the setup on Dec 3, 2026'),
    (
      {'source': 'setup_assistant'},
      'Switched on with the setup through an assistant on Dec 3, 2026',
      'Switched off with the setup through an assistant on Dec 3, 2026',
    ),
    (
      {'source': 'saved_configuration', 'name': 'Yoga studio', 'version': 2},
      'Came with the configuration Yoga studio, version 2, on Dec 3, 2026',
      'Switched off with the configuration Yoga studio, version 2, on Dec 3, 2026',
    ),
    (
      {'source': 'file'},
      'Switched on with a configuration file on Dec 3, 2026',
      'Switched off with a configuration file on Dec 3, 2026',
    ),
    (
      {'source': 'creation'},
      'Switched on when the business was created, on Dec 3, 2026',
      'Switched off when the business was created, on Dec 3, 2026',
    ),
    (
      {'source': 'deployment'},
      'Came with the installation on Dec 3, 2026',
      'Switched off with the installation on Dec 3, 2026',
    ),
  ];

  for (final (source, onLine, offLine) in ways) {
    for (final on in [true, false]) {
      testWidgets('a switch that is ${on ? 'on' : 'off'}, from $source, says so', (tester) async {
        final answer = {
          'choices': [_row(source, on: on)],
        };
        final read = (await tester.runAsync(() => _answered(answer)))!;
        await _open(tester, InMemoryFeatureChoices(read), on: on);
        expect(_shown(tester), on ? onLine : offLine);
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('a source, a function and a kind this app does not know leave no line and no error', () async {
    final read = await _answered({
      'choices': [
        _row({'source': 'a way of a newer server'}),
        _row({'source': 'by_hand'}, key: 'aFunctionOfANewerServer'),
        _row({'source': 'business_kind', 'kind': 'circus'}, key: 'sessions'),
      ],
    });
    expect(read.keys, [WorkspaceFeature.sessions]);
    final circus = read[WorkspaceFeature.sessions]!;
    expect(featureChoiceLine(AppLocalizationsEn(), AppFormat.fallback, circus), isNull);
  });

  test('a server of before, which has no such function, says nothing of any switch', () async {
    final before = await _answered({
      'code': PgCode.pgrstFunctionNotFound,
      'message': 'Could not find the function public.feature_choices_v1(p_workspace) in the schema cache',
    }, status: 404);
    expect(before, isEmpty);
  });

  test('any other refusal of the server is passed on', () async {
    final refused = _answered({'code': DkCode.dkn01, 'message': 'only an owner sees who chose the features'}, status: 400);
    await expectLater(refused, throwsA(isA<PostgrestException>()));
  });

  testWidgets('without a record the line is left out', (tester) async {
    final choices = InMemoryFeatureChoices();
    await _open(tester, choices);
    expect(choices.reads, 1);
    expect(_line, findsNothing);
    expect(find.byKey(const ValueKey('feature-detail-change')), findsOneWidget);
  });

  testWidgets('a failed read leaves the line out, the page works on, and the next opening reads again', (tester) async {
    final choices = InMemoryFeatureChoices({
      _feature: FeatureChoice(on: true, at: _at, source: FeatureChoiceSource.setup),
    })..failure = Exception('no line');
    await _open(tester, choices);
    expect(_line, findsNothing);
    expect(find.byKey(const ValueKey('feature-detail-change')), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.byKey(const ValueKey('feature-detail-change')))).pop();
    await tester.pumpAndSettle();
    choices.failure = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_shown(tester), 'Switched on with the setup on Dec 3, 2026');
  });

  testWidgets('a record of another state than the switch shows is left out', (tester) async {
    await _open(
      tester,
      InMemoryFeatureChoices({_feature: FeatureChoice(on: false, at: _at, source: FeatureChoiceSource.byHand)}),
    );
    expect(_line, findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('the longest line stands whole at ${width.round()} in ${locale.languageCode}, text times 1.3', (tester) async {
        await _open(
          tester,
          InMemoryFeatureChoices({
            _feature: FeatureChoice(
              on: false,
              at: _at,
              source: FeatureChoiceSource.savedConfiguration,
              name: 'Yoga und Pilates am Wasserturm, Kurse und Räume',
              version: '12',
            ),
          }),
          on: false,
          size: Size(width, 900),
          locale: locale,
          textScale: 1.3,
        );
        expect(_shown(tester), allOf(contains('Yoga und Pilates am Wasserturm'), contains('12'), contains('2026')));
        expect(tester.renderObject<RenderBox>(_line).size.width, lessThanOrEqualTo(width));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
