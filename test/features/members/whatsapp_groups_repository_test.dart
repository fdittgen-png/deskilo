// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups in memory follow the server's rules: each person is given those meant for them, older apps see the marked group while
// it is in use and for everybody, and what people say of a link counts for that link.
import 'package:deskilo/app/desk_members/demo_whatsapp_groups.dart';
import 'package:deskilo/features/members/data/in_memory_whatsapp_groups.dart';
import 'package:deskilo/features/members/data/whatsapp_group_rows.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/domain/whatsapp_group_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

const _link = 'https://chat.whatsapp.com/EveryCode1';

void main() {
  late String? me;
  late bool inClass;
  late String older;
  late InMemoryWhatsappGroups groups;

  setUp(() {
    me = 'member-1';
    inClass = false;
    older = _link;
    groups = InMemoryWhatsappGroups(
      const [
        ManagedWhatsappGroup(id: 'all', name: 'Everyone', link: _link, olderApps: true),
        ManagedWhatsappGroup(
          id: 'yoga',
          name: 'Yoga',
          link: 'https://chat.whatsapp.com/YogaCode1',
          audience: WhatsappAudience(WhatsappAudienceKind.classOf, id: 'class-1'),
        ),
      ],
      me: () => me,
      isMeant: (audience) => audience.kind == WhatsappAudienceKind.everybody || inClass,
      manages: () => me == 'owner',
      onOlderLink: (_, link) async => older = link,
    );
  });

  /// The names the person is given.
  Future<List<String>> names() async => [for (final group in await groups.mine('ws')) group.name];

  test('a group for one class is unknown to everybody else', () async {
    expect(await names(), ['Everyone']);
    await expectLater(groups.open('ws', 'yoga'), throwsA(isA<WhatsappGroupRefused>()));
    inClass = true;
    expect(await names(), ['Everyone', 'Yoga']);
    expect((await groups.open('ws', 'yoga')).link, endsWith('YogaCode1'));
    me = null;
    expect(await names(), isEmpty);
  });

  test('older apps see the marked group only while it is in use and for everybody', () async {
    me = 'owner';
    await groups.arrange('ws', ['yoga', 'all']);
    await groups.save('ws', groupId: 'all', requestId: 'r1', seen: {'in_use': true}, changes: {'in_use': false});
    expect(older, isEmpty);
    await groups.save('ws', groupId: 'all', requestId: 'r2', seen: {'in_use': false}, changes: {'in_use': true});
    expect(older, _link);
    final saved = await groups.save(
      'ws',
      groupId: 'all',
      requestId: 'r3',
      seen: {'audience': WhatsappAudience.everybody.toJson()},
      changes: {'audience': const WhatsappAudience(WhatsappAudienceKind.site, id: 'site-1').toJson()},
    );
    expect(saved.becameRestricted, isTrue);
    expect(older, isEmpty);
  });

  test('a report counts for the link that was shown', () async {
    final shown = (await groups.mine('ws')).single;
    expect(await groups.markBroken('ws', 'all', requestId: 'mark', broken: true, linkVersion: shown.linkVersion), isTrue);
    me = 'owner';
    expect((await groups.all('ws')).first.reports, 1);
    await groups.save('ws', groupId: 'all', requestId: 'r1', seen: {'link': _link}, changes: {'link': 'https://chat.whatsapp.com/EveryCode2'});
    expect((await groups.all('ws')).first.reports, 0);
    expect(await groups.markBroken('ws', 'all', requestId: 'mark', broken: true, linkVersion: shown.linkVersion), isFalse);
    expect((await groups.all('ws')).first.reports, 0);
  });

  test('that one is in the group is said and taken back, and only managers read all groups', () async {
    await groups.markJoined('ws', 'all', requestId: 'mark', joined: true);
    expect((await groups.mine('ws')).single.joined, isTrue);
    await groups.markJoined('ws', 'all', requestId: 'mark', joined: false);
    expect((await groups.mine('ws')).single.joined, isFalse);
    await expectLater(groups.all('ws'), throwsA(isA<WhatsappGroupRefused>()));
  });

  test('the Demo has three groups, one of which older apps see, with invented links of their own', () {
    expect(demoWhatsappGroups, hasLength(3));
    expect(demoWhatsappGroups.where((group) => group.olderApps).single.audience.kind, WhatsappAudienceKind.everybody);
    expect({for (final group in demoWhatsappGroups) group.link}, hasLength(3));
    expect(demoWhatsappGroups.map((group) => group.link), everyElement(startsWith('https://chat.whatsapp.com/Demo')));
  });

  test('an audience this app does not know is for nobody it can name, never for everybody', () {
    expect(whatsappAudienceOf(const {'kind': 'planet'}).kind, WhatsappAudienceKind.unknown);
  });

  test('for whom a group is, as the server says it; an answer without it is read as well', () {
    const answer = {'id': 'g', 'name': 'Yoga', 'purpose': '', 'link': _link, 'link_version': 1, 'open_to_everybody': false, 'joined': false, 'broken': false};
    final (now, before) = (myWhatsappGroupOf({...answer, 'for': const {'kind': 'class', 'id': 'c1'}}), myWhatsappGroupOf(answer));
    expect((now.audience?.kind, now.audience?.id), (WhatsappAudienceKind.classOf, 'c1'));
    expect((before.name, before.audience), ('Yoga', null));
    expect(myWhatsappGroupOf({...answer, 'for': null}).audience, isNull, reason: 'a group for roles says nothing about them');
  });
}
