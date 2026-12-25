// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which conversations the inbox shows, and under which heading each of them stands.
import 'package:deskilo/features/directory/domain/inbox_order.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 5, 14, 9);

InboxEntry _entry(
  String id, {
  String? business,
  String title = 'Ana',
  String body = 'Hello',
  int unread = 0,
  int daysAgo = 0,
}) => InboxEntry(
  source: '',
  kind: business == null ? MessageContextKind.account : MessageContextKind.space,
  contextId: id,
  lastAt: _now.subtract(Duration(days: daysAgo)),
  workspaceId: business,
  workspaceName: business == null ? '' : 'Business $business',
  title: title,
  lastBody: body,
  unread: unread,
);

List<String> _ids(Iterable<InboxEntry> entries) => [for (final entry in entries) entry.contextId];

void main() {
  InboxMarked marked({Set<String> pinned = const {}, Set<String> archived = const {}}) => (
    pinned: (entry) => pinned.contains(entry.contextId),
    archived: (entry) => archived.contains(entry.contextId),
  );
  final entries = [
    _entry('ana', unread: 2),
    _entry('desk', business: 'a', title: 'Zoé', body: 'Is the kitchen free?'),
    _entry('old', business: 'b', unread: 1),
    _entry('put-away', business: 'a', unread: 3),
  ];
  final marks = marked(archived: {'put-away'});
  List<String> shown({InboxView view = InboxView.all, String? place, String words = ''}) =>
      _ids(inboxShown(entries, (view: view, place: place, words: words), marks));

  test('what is archived stands in its own view and in no other, unread or not', () {
    expect(shown(), ['ana', 'desk', 'old']);
    expect(shown(view: InboxView.unread), ['ana', 'old']);
    expect(shown(view: InboxView.archived), ['put-away']);
  });

  test('a place is a business, or what is said between people', () {
    expect(shown(place: 'a'), ['desk']);
    expect(shown(place: betweenPeople), ['ana']);
    expect(shown(place: 'a', view: InboxView.archived), ['put-away']);
    expect(shown(place: 'nowhere'), isEmpty);
    expect(inboxBusinesses(entries), {'a': 'Business a', 'b': 'Business b'});
  });

  test('words are looked for in the name, the last words and the business, without accents or capitals', () {
    expect(shown(words: ' zoe '), ['desk']);
    expect(shown(words: 'KITCHEN'), ['desk']);
    expect(shown(words: 'business b'), ['old']);
    expect(shown(words: 'zoe', place: 'b'), isEmpty);
  });

  test('pinned comes first, then today, yesterday and what is older; a heading with nothing under it is left out', () {
    final all = [
      _entry('now'),
      _entry('ahead', daysAgo: -1),
      _entry('yesterday', daysAgo: 1),
      _entry('kept', daysAgo: 40),
      _entry('older', daysAgo: 9),
    ];
    final headings = inboxByHeading(
      all,
      pinned: marked(pinned: {'kept'}).pinned,
      daysAgo: (at) => _now.difference(at).inDays,
    );
    expect(headings.keys, InboxHeading.values);
    expect(headings.map((heading, under) => MapEntry(heading, _ids(under))), {
      InboxHeading.pinned: ['kept'],
      InboxHeading.today: ['now', 'ahead'],
      InboxHeading.yesterday: ['yesterday'],
      InboxHeading.earlier: ['older'],
    }, reason: 'a server whose clock runs ahead is still today');

    expect(inboxByHeading(all.take(1), pinned: (_) => false, daysAgo: (_) => 0).keys, [InboxHeading.today]);
    expect(inboxByHeading(const [], pinned: (_) => false, daysAgo: (_) => 0), isEmpty);
  });
}
