// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Discover says which business is a test, and lists a business and its test side once: what is asked of a server that offers
// that list and of one that does not, and the mark in the list, on the map's card and on the page, on a phone and wide.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/ui/kit/test_mark.dart';
import 'package:deskilo/features/directory/data/supabase_public_discovery_repository.dart';
import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/directory_carousel.dart';
import 'package:deskilo/features/directory/presentation/directory_row.dart';
import 'package:deskilo/features/directory/presentation/public_page_editor.dart';
import 'package:deskilo/features/directory/presentation/public_workspace_view.dart';
import 'package:deskilo/features/directory/providers/test_side_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _source = DirectorySource('https://a.example', 'sb_publishable_remote_test_key');
const _sentence = 'A test business: nothing here is booked or invoiced for real.';

/// A published business; [test] is what its server says, null where it says nothing.
PublicWorkspace _place(String id, {Object? test}) => PublicWorkspace(id, _source.origin, _source.key, {
  'name': 'Place $id',
  'host_type': 'company',
  'address': '1 Weir Street, 34120 Pézenas',
  'test': ?test,
});

/// A repository whose server answers [descriptor], and every request it was sent.
(SupabasePublicDiscoveryRepository, List<Uri>) _server(http.Response Function() descriptor) {
  final asked = <Uri>[];
  final client = MockClient((request) async {
    asked.add(request.url);
    if (request.url.path.endsWith('/public_network_descriptor')) return descriptor();
    final row = {
      'workspace_id': '00000000-0000-4000-8000-000000000001',
      'name': 'Attic',
      'updated_at': '2026-12-26T10:00:00+00:00',
      'document': {'name': 'Attic', 'host_type': 'company', 'test': true},
    };
    return _json([for (var i = 0; i < 25; i++) row], request: request);
  });
  return (
    SupabasePublicDiscoveryRepository(
      directoryHome: () async => BackendEndpoint(_source.origin, _source.key),
      transport: () => client,
    ),
    asked,
  );
}

http.Response _json(Object? body, {int status = 200, http.BaseRequest? request}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
  request: request ?? http.Request('GET', Uri.parse(_source.origin)),
);

Object? _descriptor() =>
    (jsonDecode(File('test/fixtures/public_network/descriptor_current.json').readAsStringSync()) as Map)['descriptor'];

void main() {
  test('a server that offers the list without test sides is asked it, with the filters, the order and the page', () async {
    final (repository, asked) = _server(() => _json(_descriptor()));
    final page = await repository.workspaces(_source, 'attic', page: 1, kind: 'studio');
    final list = asked.last;
    expect(list.path, '/rest/v1/rpc/public_workspace_listing');
    expect(list.queryParameters['order'], 'document->test.asc.nullsfirst,name.asc.nullslast,workspace_id.asc.nullslast');
    expect(list.queryParameters['search_text'], 'ilike.%attic%');
    expect(list.queryParameters['document->kinds'], 'cs.["studio"]');
    expect((list.queryParameters['offset'], list.queryParameters['limit']), ('25', '25'));
    expect(page.cards.first.isTest, isTrue);
    expect(page.more, isTrue);
  });

  test('a server of before is asked its cards as they are, and the next pages stay with the read that began', () async {
    var descriptor = _json({'code': PgCode.pgrstFunctionNotFound, 'message': 'no function'}, status: 404);
    final (repository, asked) = _server(() => descriptor);
    await repository.workspaces(_source, '');
    expect(asked.last.path, '/rest/v1/public_workspace_cards');

    descriptor = _json(_descriptor());
    repository.negotiator.forget(_source.origin);
    await repository.workspaces(_source, '', page: 1);
    expect(asked.last.path, '/rest/v1/public_workspace_cards', reason: 'one listing never changes its order between pages');
    await repository.workspaces(_source, '');
    expect(asked.last.path, '/rest/v1/rpc/public_workspace_listing', reason: 'read again from its beginning');
  });

  test('only the word of the server makes a test: nothing said, or something else said, is no mark', () {
    expect(_place('1', test: true).isTest, isTrue);
    for (final said in [null, false, 'true']) {
      expect(_place('1', test: said).isTest, isFalse, reason: '$said');
    }
  });

  test('the Demo lists a pair once and a test that stands alone last, and still opens the test side', () async {
    final directory = FakeDirectoryRepository()
      ..cards.addAll([_place('alone'), _place('side'), _place('real')])
      ..isTest = ((id) => id != 'real')
      ..realSideOf = (id) => id == 'side' ? 'real' : null;
    final page = await directory.workspaces(_source, '');
    expect([for (final c in page.cards) (c.id, c.isTest)], [('real', false), ('alone', true)]);
    expect((await directory.detail(_place('side')))!.isTest, isTrue);
    directory.cards.removeWhere((c) => c.id == 'real');
    expect([for (final c in (await directory.workspaces(_source, '')).cards) c.id], ['alone', 'side']);
  });

  for (final width in [390.0, 1366.0]) {
    /// [child] on a window of [width].
    Future<void> pump(WidgetTester tester, Widget child, {Set<String> tests = const {}}) async {
      await pumpApp(
        tester,
        child,
        size: Size(width, 1000),
        overrides: [
          ...standardTestOverrides(auth: FakeAuthRepository.signedIn()),
          testSideIdsProvider.overrideWithValue(tests),
        ],
      );
      await tester.pumpAndSettle();
    }

    testWidgets('$width wide: the list and the card of the map mark the test and only the test', (tester) async {
      final places = [_place('real'), _place('attic', test: true)];
      await pump(
        tester,
        Scaffold(
          body: ListView(
            children: [
              for (final p in places) DirectoryRow(workspace: p, selected: false, onView: () {}, onLocate: () {}),
            ],
          ),
        ),
      );
      Finder markIn(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TestMark));
      expect(markIn('directory-row-${_source.origin}/attic'), findsOneWidget);
      expect(find.byType(TestMark), findsOneWidget);

      for (final p in places) {
        await pump(
          tester,
          Scaffold(body: DirectoryCarousel(workspaces: [p], selected: p, onSelect: (_) {}, onOpen: (_) {})),
        );
        expect(markIn('directory-card-${_source.origin}/${p.id}'), p.isTest ? findsOneWidget : findsNothing);
      }
    });

    testWidgets('$width wide: the page of a test says so under its name, another page says nothing', (tester) async {
      await pump(tester, PublicWorkspaceView(workspace: _place('attic', test: true), preview: true));
      expect(find.byType(TestMark), findsOneWidget);
      expect(find.text(_sentence), findsOneWidget);
      expect(tester.getTopLeft(find.text(_sentence)).dy, greaterThan(tester.getTopLeft(find.text('Place attic').first).dy));

      await pump(tester, PublicWorkspaceView(workspace: _place('real'), preview: true));
      expect(find.byType(TestMark), findsNothing);
      expect(find.text(_sentence), findsNothing);
    });

    testWidgets('$width wide: the line stands before the switch of a test business and not of a real one', (tester) async {
      const line = ValueKey('publish-test-line'), key = ValueKey('public-page-editor-portal-published');
      await pump(tester, const PublicPageEditor(), tests: {'ws-1'});
      expect(tester.getBottomLeft(find.byKey(line)).dy, lessThanOrEqualTo(tester.getTopLeft(find.byKey(key)).dy));

      await pump(tester, const PublicPageEditor());
      expect(find.byKey(key), findsOneWidget);
      expect(find.byKey(line), findsNothing);
    });
  }
}
