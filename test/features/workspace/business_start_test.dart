// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business created with everything its owner answered: the one request, a server that does not know it yet, a kind that
// changed since it was read, the same request again, and the Demo.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/demo_business_start_wiring.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/application/start_workspace.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start.dart';
import 'package:deskilo/features/workspace/domain/new_workspace.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_question.dart';
import 'package:deskilo/features/workspace/domain/workspace_repository.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

const _start = BusinessStart(
  kind: ReviewedKind(kind: 'shop', moreKinds: ['service'], version: 3, digest: 'd3'),
  shopType: 'bakery',
  flags: {'moneyTab': true, 'counterReceipts': true, 'placeBooking': false},
  setup: SetupProfile(
    answers: SetupAnswers({'vat_registered'}),
    levels: {},
    provenance: SetupProvenance(answerSources: {'vat_registered': SetupAnswerSource.owner}, undecided: {'keep_books'}),
  ),
  tax: BusinessStartTax.registered([VatRate(label: 'Standard', percent: 20, isDefault: true)]),
);

/// A server that answers each function or table (the last part of the path) with [answers]: a status and a body. What was
/// asked goes to [asked].
SupabaseWorkspaceRepository _server(List<(String, Object?)> asked, (int, Object?) Function(String name) answers) =>
    SupabaseWorkspaceRepository(
      SupabaseClient('https://start.example.test', 'anon', httpClient: MockClient((request) async {
        final name = request.url.pathSegments.last;
        asked.add((name, request.body.isEmpty ? null : jsonDecode(request.body)));
        final (status, body) = answers(name);
        return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'}, request: request);
      })),
    );

/// The answer of a server that does not know a function.
const _unknown = (404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'Could not find the function', 'details': null, 'hint': null});

/// The owner says Create, with [start].
Future<({StartOutcome outcome, String? workspaceId})> _create(WorkspaceRepository workspaces, {BusinessStart? start = _start, String country = 'FR'}) =>
    WorkspaceStart(workspaces).create(
      NewWorkspace(
        name: ' Corner ',
        countryCode: country,
        currencyCode: 'EUR',
        timezone: 'Europe/Paris',
        requestId: 'r-1',
        withTwin: true,
        start: start,
      ),
    );

void main() {
  test('everything goes in one request', () async {
    final asked = <(String, Object?)>[];
    final made = await _create(_server(asked, (_) => (200, {'workspace_id': 'ws-9', 'replayed': false, 'left_off': <String>[]})));
    expect(made, (outcome: StartOutcome.created, workspaceId: 'ws-9'));
    final (name, body) = asked.single;
    expect(name, 'create_business_v1');
    final sent = body! as Map<String, Object?>;
    expect(sent, containsPair('p_client_request_id', 'r-1'));
    expect(sent, containsPair('p_name', 'Corner'));
    expect(sent, containsPair('p_with_twin', true));
    expect(sent['p_flags'], isA<Map<String, Object?>>().having((f) => f, 'what every new business has', isNotEmpty));
    expect(sent['p_kind'], {
      'kind': 'shop', 'more_kinds': 'service', 'shop_type': 'bakery', 'profile_version': 3, 'profile_digest': 'd3',
      'flags': {'moneyTab': true, 'counterReceipts': true, 'placeBooking': false},
    });
    expect(sent['p_setup'], isA<Map<String, Object?>>()
        .having((s) => (s['answers']! as Map)['vat_registered'], 'the answer', true)
        .having((s) => s['answer_sources'], 'where it came from', {'vat_registered': 'owner'})
        .having((s) => s['undecided'], 'not sure yet', ['keep_books'])
        .having((s) => s['catalogue_version'], 'the questions of this app', setupCatalogueVersion));
    expect((sent['p_tax']! as Map)['regime'], 'vat_registered');
    expect(((sent['p_tax']! as Map)['rates'] as List).single, containsPair('is_default', true));
  });

  test('without a start the request is the one of the last release', () async {
    final asked = <(String, Object?)>[];
    await _create(_server(asked, (_) => (200, 'ws-9')), start: null);
    expect(asked.single.$1, 'create_workspace_once');
  });

  test('a business that is not registered sends no rate', () {
    expect(const BusinessStartTax.smallBusiness().toJson(), {'regime': 'exempt'});
    expect(const BusinessStartTax.outsideVat().toJson(), {'regime': 'not_subject'});
  });

  test('an older server makes the business and then what it can write', () async {
    final asked = <(String, Object?)>[];
    final made = await _create(_server(asked, (name) => switch (name) {
      'create_business_v1' => _unknown,
      'create_workspace_once' => (200, 'ws-9'),
      'apply_business_kind_v1' => (200, {'kind_stage': 'applied', 'flags_stage': 'applied'}),
      'save_setup_journey_v2' => (200, {'version': 1}),
      'workspaces' => (200, [{'id': 'ws-9'}]),
      'vat_rates' => (200, <Object?>[]),
      _ => (200, null),
    }));
    expect(made.workspaceId, 'ws-9');
    expect([for (final (name, _) in asked) name], [
      'create_business_v1', 'create_workspace_once', 'apply_business_kind_v1', 'save_setup_journey_v2', 'workspaces', 'vat_rates', 'set_vat_rates', //
    ]);
    expect(asked[4].$2, {'vat_regime': 'vat_registered', 'vat_regime_confirmed_at': 'now'});
  });

  test('a step an older server refuses does not take the business away, and the others are still done', () async {
    final asked = <(String, Object?)>[];
    final made = await _create(_server(asked, (name) => switch (name) {
      'create_business_v1' => _unknown,
      'create_workspace_once' => (200, 'ws-9'),
      'workspaces' => (200, [{'id': 'ws-9'}]),
      // the rates of the first attempt are there: the same creation again adds none
      'vat_rates' => (200, [{'id': 'rate-1'}]),
      _ => (400, {'code': DkCode.dkx11, 'message': 'no', 'details': null, 'hint': null}),
    }));
    expect(made, (outcome: StartOutcome.created, workspaceId: 'ws-9'));
    expect([for (final (name, _) in asked) name], containsAll(['apply_business_kind_v1', 'workspaces', 'vat_rates']));
    expect([for (final (name, _) in asked) name], isNot(contains('set_vat_rates')));
  });

  test('a kind that changed since it was read creates nothing and says so', () async {
    final asked = <(String, Object?)>[];
    await expectLater(
      _create(_server(asked, (_) => (400, {'code': DkCode.dkx11, 'message': 'changed', 'details': '{"problem": "profile_changed"}', 'hint': null}))),
      throwsA(isA<BusinessStartProfileChanged>()),
    );
    expect(asked, hasLength(1), reason: 'no second way around the refusal');
  });

  test('another refusal stays what the server said', () async {
    await expectLater(
      _create(_server([], (_) => (400, {'code': DkCode.dkx11, 'message': 'unknown', 'details': '{"problem": "kind"}', 'hint': null}))),
      throwsA(isNot(isA<BusinessStartProfileChanged>())),
    );
  });

  test('in the Demo the business has its kind, its functions, its answers and its place in VAT', () async {
    final demo = FakeWorkspaceRepository.withWorkspace();
    final money = DemoMoney();
    final settings = FakeSettingsRepository([
      for (final row in jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List)
        SettingDefinition.fromJson(row as Map<String, Object?>),
    ]);
    final setup = FakeLocalSetupRepository();
    demo.keepBusinessStart = (id, start, request) => keepDemoBusinessStart(
      settings,
      setup,
      id,
      start,
      request,
      keepRates: money.keepRatesOfCreated,
    );
    final id = (await _create(demo, country: 'PT')).workspaceId!;
    final made = (await demo.fetchMyWorkspaces()).singleWhere((w) => w.id == id);
    expect(made.vatRegime, 'vat_registered');
    expect(made.vatRegimeConfirmedAt, isNotNull);
    expect(made.featureFlags, {'moneyTab': true, 'placeBooking': false}, reason: 'Portugal has no till');
    expect((await setup.setupJourney(id))!.answers['vat_registered'], isTrue);
    expect(money.vatRates, isEmpty, reason: 'the business beside it keeps its own rates');
    final rates = await money.taxReporting.fetchVatRates(id);
    expect(rates.where((r) => r.isDefault), hasLength(1));
    expect(rates.map((r) => r.id), everyElement(isNotEmpty));
    expect((await _create(demo, country: 'PT')).workspaceId, id, reason: 'the same request, the same business');
    expect(demo.businessStarts, hasLength(1));
  });

  test('in the Demo a kind that changed creates nothing, and the next request does', () async {
    final demo = FakeWorkspaceRepository.withWorkspace()..kindProfileMoved = true;
    final before = (await demo.fetchMyWorkspaces()).length;
    await expectLater(_create(demo), throwsA(isA<BusinessStartProfileChanged>()));
    expect(await demo.fetchMyWorkspaces(), hasLength(before));
    expect((await _create(demo)).outcome, StartOutcome.created);
  });
}
