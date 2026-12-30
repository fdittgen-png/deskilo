// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2559 C2 — XNOTIF / XPRIV-SPLIT at the opener: a tap for W-A while W-B is
// open selects W-A and opens the kind's screen there; a tap for a workspace
// of another account, of an unknown host or while signed out opens the
// neutral landing and selects nothing. A connected workspace is selected by
// its own verification, never by the opener.
import 'package:deskilo/app/notification_tap_routing.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/core/push/notification_reference.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, String> _tap(String installation, String workspace,
        {String kind = 'pending_request'}) =>
    {
      'v': '1',
      'kind': kind,
      'src': 'w',
      'inst': installation,
      'ws': workspace,
      'ref_kind': 'event',
      'ref_id': 'ev-1',
    };

/// #2556 — a message of the workspace conversation conv-1.
Map<String, String> _message(String installation, String workspace) => {
      ..._tap(installation, workspace, kind: 'member_note'),
      'ref_kind': 'note',
      'ref_id': 'n-1',
      'conv': 'conv-1',
    };

class _Harness {
  _Harness({
    this.signedIn = true,
    this.mine = const {'ws-a', 'ws-b'},
    this.connected = const {},
    this.lists = true,
  });

  /// Whether a connected server still lists the business for the account.
  final bool lists;

  final bool signedIn;
  final Set<String> mine;
  final Map<String, String> connected;
  final selected = <String>[];
  final went = <String>[];

  late final opener = NotificationTapOpener(
    facts: () async => signedIn
        ? TapFacts(
            homeInstallationId: 'inst-home',
            homeWorkspaceIds: () async => mine,
            connectedSourceOf: (id) async => connected[id],
            verifyConnected: (_, _) async => lists,
          )
        : null,
    selectLocal: selected.add,
    go: went.add,
  );
}

void main() {
  test('W-A tapped while W-B is open: W-A is selected, its screen opens',
      () async {
    final h = _Harness();
    final d = await h.opener.open(_tap('inst-home', 'ws-a'));
    expect(d, isA<OpenInWorkspace>());
    expect(h.selected, ['ws-a']);
    expect(h.went, ['/pending']);
  });

  test('another account\'s workspace: neutral landing, nothing selected',
      () async {
    final h = _Harness(mine: {'ws-b'});
    await h.opener.open(_tap('inst-home', 'ws-a'));
    expect(h.selected, isEmpty);
    expect(h.went, [kMeHome]);
  });

  for (final kind in ['business_moved', 'old_records_question', 'old_records_goes']) {
    test('$kind opens the page of the move, and the same page when nobody belongs to the business here any more', () async {
      final h = _Harness();
      await h.opener.open(_tap('inst-home', 'ws-a', kind: kind));
      expect(h.selected, ['ws-a']);
      expect(h.went, ['/moved']);
      final gone = _Harness(mine: {'ws-b'});
      await gone.opener.open(_tap('inst-home', 'ws-a', kind: kind));
      expect(gone.selected, isEmpty);
      expect(gone.went, ['/moved/ws-a?server=inst-home']);
      final connected = _Harness(connected: {'inst-c': 'https://c.example'}, lists: false);
      await connected.opener.open(_tap('inst-c', 'ws-a', kind: kind));
      expect(connected.selected, isEmpty);
      expect(connected.went, ['/moved/ws-a?server=inst-c'], reason: 'the server that sent it is asked, not the one that is open');
    });
  }

  test('signed out: neutral landing, nothing selected', () async {
    final h = _Harness(signedIn: false);
    await h.opener.open(_tap('inst-home', 'ws-a'));
    expect(h.selected, isEmpty);
    expect(h.went, [kMeHome]);
  });

  test('the same workspace id from another host is not this one', () async {
    final h = _Harness();
    await h.opener.open(_tap('inst-elsewhere', 'ws-a'));
    expect(h.selected, isEmpty);
    expect(h.went, [kMeHome]);
  });

  test('a connected host\'s workspace opens without a local selection',
      () async {
    final h = _Harness(connected: {'inst-c': 'https://c.example'});
    await h.opener.open(_tap('inst-c', 'ws-c', kind: 'member_mention'));
    expect(h.selected, isEmpty);
    expect(h.went, ['/messages']);
  });

  test('a malformed tap lands neutrally', () async {
    final h = _Harness();
    await h.opener.open(const {'kind': 'member_note'});
    expect(h.selected, isEmpty);
    expect(h.went, [kMeHome]);
  });

  group('#2556 a message of a conversation', () {
    test('opens the conversation in the messenger, which authorizes it; no '
        'workspace is selected for it', () async {
      final h = _Harness();
      await h.opener.open(_message('inst-home', 'ws-a'));
      expect(h.selected, isEmpty);
      expect(h.went, [conversationLocation('', 'conv-1')]);
      expect(
        Uri.parse(h.went.single).queryParameters['conversation'],
        '|space|conv-1',
      );
      expect(Uri.parse(h.went.single).path, '/me/messages');
    });

    test('on a connected installation, the link names that source', () async {
      final h = _Harness(connected: {'inst-c': 'https://c.example'});
      await h.opener.open(_message('inst-c', 'ws-c'));
      expect(
        Uri.parse(h.went.single).queryParameters['conversation'],
        'https://c.example|space|conv-1',
      );
    });

    test('another account\'s workspace still lands neutrally', () async {
      final h = _Harness(mine: {'ws-b'});
      await h.opener.open(_message('inst-home', 'ws-a'));
      expect(h.went, [kMeHome]);
    });
  });
}
