// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A meeting saved again after a lost answer is there once, and a change made
// from an older version is refused: the same rules are asked of the Demo and
// of the server's repository.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_me_meetings.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/me/application/me_meeting_commands.dart';
import 'package:deskilo/features/me/data/supabase_me_meeting_repository.dart';
import 'package:deskilo/features/me/domain/me_meeting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One meeting as the server keeps it.
class _Row {
  _Row(this.id, this.request);
  final String id;
  final String request;
  String lastRequest = '';
  int revision = 0;
  Map<String, Object?> content = const {};
  Set<String> guests = {};
  List<String> leftOut = const [];
}

/// The meetings of the server, kept in memory by the rules of
/// me_meeting_save_v2, or as an installation from before it
/// ([knowsRequests] false).
class _Server {
  _Server({this.knowsRequests = true});
  final bool knowsRequests;
  final calls = <({String name, Map<String, Object?> params})>[];
  final rows = <_Row>[];

  /// Who accepts invitations.
  final open = {'u-ana', 'u-ben'};

  /// What the next call meets instead of an answer: a status with its body.
  ({int status, String body})? refuseNext;

  late final client = SupabaseClient(
    'http://localhost:54321',
    'anon-key',
    httpClient: MockClient((request) async {
      final name = request.url.pathSegments.last;
      final params = jsonDecode(request.body) as Map<String, Object?>;
      calls.add((name: name, params: params));
      final (status, body) = _answer(name, params);
      return http.Response(body, status, headers: {'content-type': 'application/json'}, request: request);
    }),
  );

  (int, String) _refused(String code, {Object? detail, int status = 400}) =>
      (status, jsonEncode({'code': code, 'message': 'refused', 'details': detail, 'hint': null}));

  (int, String) _answer(String name, Map<String, Object?> p) {
    final refusal = refuseNext;
    refuseNext = null;
    if (refusal != null) return (refusal.status, refusal.body);
    switch (name) {
      case 'me_meeting_v1':
        final m = rows.firstWhere((r) => r.id == p['p_meeting']);
        return (
          200,
          jsonEncode({
            ...m.content,
            'id': m.id,
            'mine': true,
            if (knowsRequests) 'revision': m.revision,
            'guests': [for (final g in m.guests) {'id': g, 'name': g, 'answer': 'pending'}],
          }),
        );
      case 'me_meeting_save_v1':
        final m = _Row('m-${rows.length + 1}', '');
        rows.add(m..guests = {...(p['p_guests']! as List).cast<String>()}..content = _contentOf(p));
        return (200, jsonEncode({'id': m.id}));
      case 'me_meeting_save_v2' when knowsRequests:
        return _save(p);
      default:
        return _refused(PgCode.pgrstFunctionNotFound, status: 404);
    }
  }

  Map<String, Object?> _contentOf(Map<String, Object?> p) => {
    for (final key in ['title', 'starts_at', 'ends_at', 'place', 'link', 'note']) key: p['p_$key'],
  };

  (int, String) _said(_Row m) => (200, jsonEncode({'id': m.id, 'revision': m.revision, 'dropped': m.leftOut}));

  (int, String) _save(Map<String, Object?> p) {
    final request = p['p_request']! as String, id = p['p_meeting'];
    final asked = {...(p['p_guests']! as List).cast<String>()};
    var m = rows.where((r) => id == null ? r.request == request : r.id == id).firstOrNull;
    if (m == null && id != null) return _refused(DkCode.dkn04, detail: 'meeting_not_found');
    final again = m?.lastRequest == request;
    final leftOut = {if (again) ...m!.leftOut};
    if (m != null &&
        jsonEncode(m.content) == jsonEncode(_contentOf(p)) &&
        _same(asked, {...m.guests, ...leftOut}) &&
        (again || open.containsAll(asked))) {
      return _said(m);
    }
    if (m != null && !again && p['p_revision'] != m.revision) {
      return _refused(DkCode.dk409, detail: jsonEncode({'reason': 'changed_meanwhile', 'revision': m.revision}));
    }
    final known = {...?m?.guests, ...leftOut};
    final gone = {for (final g in asked) if (!open.contains(g)) g};
    if (gone.difference(known).firstOrNull case final guest?) {
      return _refused(DkCode.dkn03, detail: jsonEncode({'reason': 'guest_unavailable', 'guest': guest}));
    }
    if (m == null) rows.add(m = _Row('m-${rows.length + 1}', request));
    m
      ..lastRequest = request
      ..revision += 1
      ..content = _contentOf(p)
      ..guests = asked.difference(gone)
      ..leftOut = [...gone];
    return _said(m);
  }

  static bool _same(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);
}

/// Loses the answers of the first [lost] saves: they arrive at [to], and
/// nobody hears it.
class _LostAnswers implements MeMeetingRepository {
  _LostAnswers(this.to, this.lost);
  final MeMeetingRepository to;
  int lost;
  int reads = 0;

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) async {
    final answer = await to.save(draft);
    if (lost-- > 0) throw TimeoutException('answer lost');
    return answer;
  }

  @override
  Future<MeMeeting> read(String id) {
    reads++;
    return to.read(id);
  }

  @override
  Future<List<MeMeetingPerson>> invitable(String query) => to.invitable(query);

  @override
  Future<void> cancel(String id) => to.cancel(id);

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) => to.answer(id, answer);
}

/// One side of the shared rules: its repository, how many meetings the person
/// organises there, two people to invite, and how one of them stops accepting
/// invitations.
typedef _Side = ({
  MeMeetingRepository repository,
  int Function() count,
  List<String> people,
  void Function(String person) closes,
});

final _now = demoSeedNow;

MeMeetingDraft _draft(
  String request, {
  String? id,
  int? revision,
  String title = 'Review',
  List<String> guests = const [],
}) => MeMeetingDraft(
  requestId: request,
  id: id,
  revision: revision,
  title: title,
  startsAt: _now.add(const Duration(hours: 2)),
  endsAt: _now.add(const Duration(hours: 3)),
  guests: guests,
);

/// Awaits a refusal and answers its code.
Future<String?> _refusal(Future<Object?> call) async {
  try {
    await call;
    return null;
  } on PostgrestException catch (e) {
    return e.code;
  }
}

/// What the Demo and the server's repository both keep.
void _sameRules(String name, Future<_Side> Function() make) {
  group('$name: one request is one meeting', () {
    test('saved twice with a lost answer in between, it is there once', () async {
      final side = await make();
      final before = side.count();
      final lost = _LostAnswers(side.repository, 1);
      final commands = MeMeetingCommands(lost);
      final draft = _draft('r-1', guests: side.people);
      expect((await commands.save(draft, now: _now)).outcome, MeMeetingSaved.failed);
      final again = await commands.save(draft, now: _now);
      expect(again.outcome, MeMeetingSaved.saved);
      expect(again.dropped, isEmpty);
      expect(side.count(), before + 1);
      expect(lost.reads, 0, reason: 'the save itself says whom it left out');
    });

    test('a title corrected twice after lost answers changes that meeting', () async {
      final side = await make();
      final before = side.count();
      final commands = MeMeetingCommands(_LostAnswers(side.repository, 2));
      for (final title in ['Reveiw', 'Revue']) {
        expect((await commands.save(_draft('r-1', title: title), now: _now)).outcome, MeMeetingSaved.failed);
      }
      expect((await commands.save(_draft('r-1'), now: _now)).outcome, MeMeetingSaved.saved);
      expect(side.count(), before + 1);
      final stands = await side.repository.save(_draft('r-1'));
      expect(stands.revision, 3);
      expect((await side.repository.read(stands.id)).title, 'Review');
    });

    test('the same save after a guest was left out answers the same again', () async {
      final side = await make();
      final [first, second, ...] = side.people;
      final set = await side.repository.save(_draft('r-1', guests: [first, second]));
      expect(set.dropped, isEmpty);
      side.closes(second);
      final change = _draft('r-2', id: set.id, revision: set.revision, title: 'Later', guests: [first, second]);
      final saved = await side.repository.save(change);
      expect(saved.dropped, [second]);
      final again = await side.repository.save(change);
      expect((again.id, again.revision), (saved.id, saved.revision));
      expect(again.dropped, [second]);
      expect([for (final g in (await side.repository.read(set.id)).guests) g.id], [first]);
    });

    test('content of another request from an older revision is refused', () async {
      final side = await make();
      final set = await side.repository.save(_draft('r-1'));
      await side.repository.save(_draft('phone', id: set.id, revision: set.revision, title: 'By phone'));
      final old = _draft('desk', id: set.id, revision: set.revision, title: 'At the desk');
      expect(await _refusal(side.repository.save(old)), DkCode.dk409);
      expect((await MeMeetingCommands(side.repository).save(old, now: _now)).outcome, MeMeetingSaved.changedMeanwhile);

      final stands = await side.repository.read(set.id);
      expect(stands.title, 'By phone');
      final saved = await side.repository.save(
        _draft('desk', id: set.id, revision: stands.revision, title: 'At the desk'),
      );
      expect(saved.revision, stands.revision! + 1);
    });

    test('a form whose first answer was lost is not somebody else', () async {
      final side = await make();
      final set = await side.repository.save(_draft('r-1'));
      await side.repository.save(_draft('form', id: set.id, revision: set.revision, title: 'First'));
      final next = await side.repository.save(_draft('form', id: set.id, revision: set.revision, title: 'Second'));
      expect(next.revision, set.revision! + 2);
      expect((await side.repository.read(set.id)).title, 'Second');
    });
  });
}

void main() {
  _sameRules('the Demo', () async {
    final fixture = DemoFixture.build();
    final demo = DemoMeMeetings(fixture);
    return (
      repository: demo,
      count: () => demo
          .calendarMeetings(DateTime(2000), DateTime(2100))
          .where((m) => m.state == 'organiser')
          .length,
      people: [for (final p in (await demo.invitable('')).take(2)) p.id],
      closes: (String person) {
        for (final key in DemoSpaceKey.values) {
          fixture.space(key).workspaces.otherMembers.removeWhere((m) => m.userId == person);
        }
      },
    );
  });
  _sameRules('the server', () async {
    final server = _Server();
    return (
      repository: SupabaseMeMeetingRepository(server.client),
      count: () => server.rows.length,
      people: const ['u-ana', 'u-ben'],
      closes: server.open.remove,
    );
  });

  test('in the Demo, calling off twice is answered twice', () async {
    final demo = DemoMeMeetings(DemoFixture.build());
    await demo.cancel('demo-meeting-1');
    await demo.cancel('demo-meeting-1');
    expect((await demo.read('demo-meeting-1')).cancelled, isTrue);
  });

  test('a meeting moved names the revision it was read at and a request of its own', () async {
    final server = _Server();
    final repository = SupabaseMeMeetingRepository(server.client);
    final set = await repository.save(_draft('r-1'));
    final commands = MeMeetingCommands(repository);
    for (var hour = 4; hour < 6; hour++) {
      final start = _now.add(Duration(hours: hour));
      final moved = await commands.moveTo(set.id, start, start.add(const Duration(hours: 1)), now: _now);
      expect(moved!.outcome, MeMeetingSaved.saved);
    }
    final saves = [for (final c in server.calls) if (c.name == 'me_meeting_save_v2') c.params];
    expect([for (final p in saves) p['p_revision']], [null, 1, 2]);
    expect({for (final p in saves) p['p_request']}, hasLength(3));
  });

  group('an installation without me_meeting_save_v2', () {
    late TraceLogger traced;
    setUp(() {
      final before = TraceLogger.instance;
      TraceLogger.instance = traced = TraceLogger();
      addTearDown(() => TraceLogger.instance = before);
    });

    test('gets the released call, traced once; who was left out is read back', () async {
      final server = _Server(knowsRequests: false);
      final repository = SupabaseMeMeetingRepository(server.client);
      final saved = await repository.save(_draft('r-1'));
      expect((saved.id, saved.revision, saved.dropped), ('m-1', null, null));
      expect([for (final c in server.calls) c.name], ['me_meeting_save_v2', 'me_meeting_save_v1']);
      expect(server.calls.last.params.keys, isNot(contains('p_request')));
      expect(server.calls.last.params.keys, isNot(contains('p_revision')));

      final result = await MeMeetingCommands(repository).save(_draft('r-2', guests: ['u-ana']), now: _now);
      expect(result.outcome, MeMeetingSaved.saved);
      expect(server.calls.last.name, 'me_meeting_v1');
      expect((await repository.read('m-1')).revision, isNull);
      expect(traced.entries, hasLength(1));
      expect(traced.entries.single.message, isNot(contains('Review')));
    });

    test('a refusal, a gateway and a lost answer lead to no released call', () async {
      for (final (status, body) in [
        (400, jsonEncode({'code': DkCode.dk409, 'message': 'the meeting was changed meanwhile'})),
        (502, '<html>502 Bad Gateway</html>'),
        (404, jsonEncode({'code': PgCode.undefinedFunction, 'message': 'function x() does not exist'})),
      ]) {
        final server = _Server()..refuseNext = (status: status, body: body);
        final repository = SupabaseMeMeetingRepository(server.client);
        await expectLater(repository.save(_draft('r-1')), throwsA(isA<PostgrestException>()));
        expect([for (final c in server.calls) c.name], ['me_meeting_save_v2']);
      }
      expect(traced.entries, isEmpty);
    });
  });
}
