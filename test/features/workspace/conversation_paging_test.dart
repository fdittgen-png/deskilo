// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 -- a long workspace conversation shows every message once and in
// order: pages are asked by time and id, so messages of the same time are
// never skipped at a page's edge (on the Demo and through the Supabase
// adapter), and a message pushed out of the newest page while older pages
// are held is still shown.
import 'dart:convert';

import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/conversation_repository.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:deskilo/features/workspace/domain/message_order.dart';
import 'package:deskilo/features/workspace/presentation/widgets/conversation_thread/conversation_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/mock_providers.dart';

final _t0 = DateTime.utc(2026, 7, 1, 9);

/// 401 messages in threes of the same time, so ties fall across both page edges (200 and 400).
List<MemberNote> _thread() => [
      for (var n = 0; n < 401; n++)
        MemberNote(
          id: 'm-${n.toString().padLeft(4, '0')}',
          workspaceId: 'ws-1',
          fromMemberId: 'member-2',
          toMemberId: 'member-1',
          body: 'message $n',
          createdAt: _t0.add(Duration(seconds: n ~/ 3)),
          conversationId: 'conv-1',
        ),
    ];

/// Every page from the newest back, as the thread reads them: the cursor is the oldest message held.
Future<List<MemberNote>> _readAll(ConversationRepository repository) async {
  final held = await repository.fetchConversationMessages('conv-1');
  while (true) {
    final oldest = held.first;
    final page = await repository.fetchConversationMessages('conv-1', before: oldest.createdAt, beforeId: oldest.id);
    if (page.isEmpty) return held;
    held.insertAll(0, page);
  }
}

Map<String, Object?> _row(MemberNote n) => {
      'id': n.id,
      'workspace_id': n.workspaceId,
      'from_member_id': n.fromMemberId,
      'to_member_id': n.toMemberId,
      'body': n.body,
      'created_at': n.createdAt.toIso8601String(),
      'conversation_id': n.conversationId,
    };

/// member_notes as PostgREST answers the adapter's query: the `created_at` filters (alone or in an `or`), the order
/// and the limit it sends, read off the request.
SupabaseClient _server(List<MemberNote> all, List<Uri> asked) => SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient((request) async {
        final q = request.url.queryParameters;
        asked.add(request.url);
        DateTime at(String v) => DateTime.parse(v.replaceAll('"', ''));
        bool keep(MemberNote n) {
          if (q['created_at'] case final lt?) return n.createdAt.isBefore(at(lt.substring(3)));
          if (q['or'] case final or?) {
            final m = RegExp(r'^\(created_at\.lt\.("[^"]+"),and\(created_at\.eq\.("[^"]+"),id\.lt\.([^)]+)\)\)$')
                .firstMatch(or)!;
            return comesBefore(n, at(m.group(1)!), m.group(3));
          }
          return true;
        }

        final order = q['order']!;
        final rows = [for (final n in all) if (keep(n)) n]..sort(compareMessages);
        final newestFirst = order.startsWith('created_at.desc') && order.contains('id.desc');
        final limited = (newestFirst ? rows.reversed : rows).take(int.parse(q['limit']!)).toList();
        return http.Response(jsonEncode([for (final n in limited) _row(n)]), 200,
            headers: {'content-type': 'application/json'}, request: request);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

void main() {
  test('the Demo answers 401 messages with ties across both page edges, complete and in order', () async {
    final all = _thread();
    final repository = FakeWorkspaceRepository.withWorkspace()..conversationMessages['conv-1'] = [...all.reversed];
    final read = await _readAll(repository);
    expect([for (final n in read) n.id], [for (final n in all) n.id]);
  });

  test('the adapter asks by time and id, and reads 401 messages with ties complete and in order', () async {
    final all = _thread();
    final asked = <Uri>[];
    final read = await _readAll(SupabaseWorkspaceRepository(_server(all, asked)));
    expect([for (final n in read) n.id], [for (final n in all) n.id]);
    expect(asked.first.queryParameters['order'], startsWith('created_at.desc'));
    expect(asked.first.queryParameters['order'], contains('id.desc'));
    expect(asked[1].queryParameters['or'], contains('id.lt.'), reason: 'an older page carries the id of its cursor');
  });

  test('a message arriving while older pages are held loses none', () async {
    final all = _thread();
    final pages = ConversationPages();
    final newest = all.sublist(201);
    await pages.loadEarlier(newest, (before, id) async {
      final older = [for (final n in all) if (comesBefore(n, before, id)) n];
      return older.sublist(older.length - conversationPageSize);
    });
    expect(pages.shown(newest), hasLength(400));
    // One more message: the newest page moves on by one, and its oldest is in no page any more.
    final arrived = MemberNote(id: 'm-9999', workspaceId: 'ws-1', fromMemberId: 'member-2', toMemberId: 'member-1',
        body: 'new', createdAt: _t0.add(const Duration(hours: 1)), conversationId: 'conv-1');
    final next = [...newest.skip(1), arrived];
    pages.newestChanged(newest, next);
    final shown = pages.shown(next);
    expect([for (final n in shown) n.id], [for (final n in [...all.skip(1), arrived]) n.id]);
    expect(shown.map((n) => n.id).toSet(), hasLength(shown.length), reason: 'each message once');
  });

  test('a message removed from a page that was not full is not kept', () {
    final all = _thread().take(5).toList();
    final pages = ConversationPages()..newestChanged(all, all.skip(1).toList());
    expect(pages.shown(all.skip(1).toList()), hasLength(4));
  });

  test('a message landed when the newest one is another, the first into an empty thread included', () {
    final all = _thread();
    expect(ConversationPages.landed(null, all.take(3).toList()), isFalse, reason: 'the first read is the opening');
    expect(ConversationPages.landed(const [], all.take(1).toList()), isTrue);
    final full = all.take(200).toList();
    expect(ConversationPages.landed(full, [...full.skip(1), all[200]]), isTrue, reason: 'the page kept its length');
    expect(ConversationPages.landed(full, full), isFalse);
  });

  test('the Demo writes a request once, as send_conversation_message_v2 does', () async {
    final repository = FakeWorkspaceRepository.withWorkspace();
    await repository.sendConversationMessage('conv-1', 'See you at nine', requestId: 'r-1');
    await repository.sendConversationMessage('conv-1', 'See you at nine', requestId: 'r-1');
    await repository.sendConversationMessage('conv-1', 'See you at nine', requestId: 'r-2');
    expect(repository.sentMessages, hasLength(2), reason: 'the same id is one message, another id another');
  });
}
