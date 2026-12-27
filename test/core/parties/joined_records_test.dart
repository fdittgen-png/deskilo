// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which records belong to one person: the record that stays and all that were joined into it, and who is left in the lists.
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/own_records.dart';
import 'package:flutter_test/flutter_test.dart';

Member _member(String id, {String? into}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: '',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  joinedInto: into,
);

void main() {
  const chain = JoinedRecords({'c': 'b', 'b': 'a', 'x': 'a'});

  test('the record that stays holds every record of the chain, a joined one only what went into it', () {
    expect(chain.recordsOf('a'), {'a', 'b', 'c', 'x'});
    expect(chain.recordsOf('b'), {'b', 'c'});
    expect(chain.recordsOf('other'), {'other'});
  });

  test('a record anywhere in the chain leads to the one that stays', () {
    expect(chain.keptOf('c'), 'a');
    expect(chain.keptOf('a'), 'a');
    expect(chain.isJoined('c'), isTrue);
    expect(chain.isJoined('a'), isFalse);
  });

  test('a circle read halfway through a change ends', () {
    const circle = JoinedRecords({'a': 'b', 'b': 'a'});
    expect(circle.recordsOf('a'), {'a', 'b'});
    expect(circle.keptOf('a'), 'a');
  });

  test('the same joinings are equal, whatever their order', () {
    expect(const JoinedRecords({'x': 'a', 'b': 'a', 'c': 'b'}), chain);
    expect(const JoinedRecords({'x': 'a', 'b': 'a', 'c': 'b'}).hashCode, chain.hashCode);
    expect(const JoinedRecords({'c': 'b', 'b': 'a', 'x': 'b'}), isNot(chain));
  });

  test('the lists leave a joined record out, and a document of before still finds it', () {
    final own = ownRecordsOf([_member('a'), _member('b', into: 'a'), _member('d')]);
    expect([for (final m in own) m.id], ['a', 'd']);
    expect([for (final m in own.withJoined) m.id], ['a', 'd', 'b']);
    expect(own.joinedRecords, const JoinedRecords({'b': 'a'}));
  });

  test('without a joining the members are the list that was read', () {
    final all = [_member('a'), _member('d')];
    expect(ownRecordsOf(all), same(all));
    expect(all.joinedRecords, JoinedRecords.none);
  });
}
