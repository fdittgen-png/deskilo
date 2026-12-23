// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one request of a kind: the type of shop in it, a server that does not take the type yet, and the Demo, which
// answers the same request once and refuses the whole when the switches moved.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/application/business_kind_commands.dart';
import 'package:deskilo/features/workspace/data/supabase_business_kind_repository.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

const _shop = BusinessKind(code: 'shop', sortOrder: 47, profileDigest: 'd');
const _reviewed = ReviewedKind(kind: 'shop', moreKinds: [], version: 1, digest: 'd');

/// A server that knows the type of shop when [takesType]; what it was sent goes to [sent].
SupabaseBusinessKindRepository _server(List<Map<String, Object?>> sent, {required bool takesType}) =>
    SupabaseBusinessKindRepository(
      SupabaseClient('https://kinds.example.test', 'anon', httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        sent.add(body);
        final known = takesType || !body.containsKey('p_shop_type');
        return http.Response(
          jsonEncode(known
              ? {'kind_stage': 'applied', 'flags_stage': 'none'}
              : {'code': PgCode.pgrstFunctionNotFound, 'message': 'Could not find the function', 'details': null, 'hint': null}),
          known ? 200 : 404,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      })),
    );

/// The settings of a business that does not edit them itself: the server refuses each.
class _ClosedSettings extends FakeSettingsRepository {
  _ClosedSettings() : super(const []);

  @override
  Future<void> setValue({String? workspaceId, required String key, required Object value, String note = ''}) =>
      throw const FormatException('configurable settings are switched off for this workspace');
}

/// Says yes to a shop of the type [shopType] through [kinds].
Future<BusinessKindOutcome> _save(BusinessKindRepository kinds, {String? shopType}) =>
    BusinessKindCommands(kinds, FakeWorkspaceRepository.withWorkspace(), _ClosedSettings()).save(
      'ws-1',
      moreKinds: const [],
      flags: const {},
      raw: const {},
      reviewed: _shop,
      shopType: shopType,
    );

void main() {
  test('the type of shop goes in the request of the kind', () async {
    final sent = <Map<String, Object?>>[];
    expect(await _save(_server(sent, takesType: true), shopType: 'bakery'), BusinessKindOutcome.applied);
    expect(sent.single, containsPair('p_shop_type', 'bakery'));
  });

  test('without a new type the request is the one of the last release', () async {
    final sent = <Map<String, Object?>>[];
    await _save(_server(sent, takesType: false));
    expect(sent.single.containsKey('p_shop_type'), isFalse);
  });

  test('a server that does not know the type saves the kind, and the owner hears that the type is not saved', () async {
    final sent = <Map<String, Object?>>[];
    final outcome = await _save(_server(sent, takesType: false), shopType: 'wholesale');
    expect(outcome, BusinessKindOutcome.shopTypeNotSaved);
    expect(sent, hasLength(2));
    expect(sent.last['p_request_id'], sent.first['p_request_id'], reason: 'the same request, without the type');
    expect(sent.last.containsKey('p_shop_type'), isFalse);
  });

  group('the Demo', () {
    late FakeWorkspaceRepository workspaces;
    late DemoBusinessKindRepository demo;
    late FakeSettingsRepository settings;
    setUp(() {
      workspaces = FakeWorkspaceRepository.withWorkspace();
      settings = FakeSettingsRepository([
        for (final row in jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List)
          SettingDefinition.fromJson(row as Map<String, Object?>),
      ]);
      demo = DemoBusinessKindRepository(settings, workspaces.setFeatureFlags);
    });

    Future<BusinessKindApplied> apply(String request, {Map<String, bool> expected = const {}, String type = 'bakery'}) =>
        demo.applyKind('ws-1',
            requestId: request, reviewed: _reviewed, flags: const {'stockManagement': true}, expected: expected, shopType: type);

    Map<String, Object?> stored() => {for (final w in settings.writes) w.key: w.value};

    test('writes kind, type and switches, and the same request only once', () async {
      expect((await apply('r-1')).flagsRefused, isFalse);
      expect(workspaces.flagWrites, hasLength(1));
      expect(stored(), containsPair('business.kind', 'shop'));
      expect(stored(), containsPair('business.shop_type', 'bakery'));
      await apply('r-1', type: 'florist');
      expect(workspaces.flagWrites, hasLength(1));
      expect(stored(), containsPair('business.shop_type', 'bakery'));
    });

    test('refuses the whole when the switches moved', () async {
      expect((await apply('r-2', expected: const {'stockManagement': true})).flagsMoved, isTrue);
      expect(stored(), isEmpty);
    });
  });
}
