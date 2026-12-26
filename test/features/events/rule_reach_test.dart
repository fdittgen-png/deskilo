// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2871 — who can decide under an approval rule, counted as the server
// counts them when it calls a rule short (workspace_readiness, 0399):
// owners always; 'members' every active member; 'listed' the listed ones;
// 'admins' the administrators the rule admits, all or the listed ones;
// a listed person who is no longer active is not counted. A rule asking
// for more is short.
import 'package:deskilo/features/events/domain/rule_reach.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:flutter_test/flutter_test.dart';

Decider _m(String id, {bool owner = false, bool admin = false, bool asks = true}) =>
    (id: id, isOwner: owner, isAdmin: admin, asks: asks);

/// The active members: the page hands in no one who has left.
final _people = [
  _m('owner', owner: true, admin: true),
  _m('admin-a', admin: true),
  _m('admin-b', admin: true),
  _m('member-1'),
  _m('member-2'),
];

ValidationPolicy _rule({
  int required = 1,
  String scope = 'admins',
  bool admins = true,
  List<String> listed = const [],
  bool ownerRequired = false,
  bool ownerSelf = false,
  bool sequential = false,
}) => ValidationPolicy(
  workspaceId: 'ws-1',
  eventType: 'payment',
  requiredCount: required,
  adminsMayValidate: admins,
  eligibleAdminIds: listed,
  ownerRequired: ownerRequired,
  ownerMaySelfValidate: ownerSelf,
  sequential: sequential,
  validatorScope: scope,
);

void main() {
  test('admins: the owner and every active administrator', () {
    expect(decidersUnder(_rule(), _people), 3);
  });

  test('admins, listed subset: the owner and the listed administrators', () {
    expect(decidersUnder(_rule(listed: ['admin-a', 'member-1']), _people), 2);
  });

  test('admins not admitted: the owner alone', () {
    expect(decidersUnder(_rule(admins: false), _people), 1);
  });

  test('listed: the owner and exactly the listed persons, any role', () {
    expect(
      decidersUnder(
        _rule(scope: 'listed', listed: ['member-1', 'someone-gone']),
        _people,
      ),
      2,
    );
  });

  test('members: the owner and every active member', () {
    expect(decidersUnder(_rule(scope: 'members'), _people), 5);
  });

  test('a scope the server does not know admits the owners alone', () {
    expect(decidersUnder(_rule(scope: 'nobody'), _people), 1);
  });

  test('short only when it asks for more than can decide', () {
    expect(ruleIsShort(_rule(required: 2), _people), isFalse);
    expect(ruleIsShort(_rule(required: 4), _people), isTrue);
  });

  test('whoever asks is not counted: the request of the only decider finds nobody', () {
    final listed = _rule(scope: 'listed', listed: ['member-1']);
    final one = [_m('owner', owner: true), _m('member-1'), _m('member-2')];
    expect(ruleIsShort(_rule(required: 3), _people), isTrue, reason: 'one of the three may ask');
    expect(ruleIsShort(_rule(required: 2), one), isTrue, reason: 'the owner is the only decider');
    expect(ruleIsShort(listed, one), isFalse, reason: 'the owner decides for the listed one, who decides for the owner');
    expect((decidersUnder(listed, one), fewestDeciders(listed, one)), (2, 1));
    expect(ruleIsShort(_rule(), [_m('admin-a', admin: true)]), isTrue, reason: 'their own request finds nobody');
    expect(ruleIsShort(_rule(), [_m('admin-a', admin: true, asks: false)]), isFalse, reason: 'who never asks');
  });

  test('an owner whom one yes satisfies decides alone, and one who may validate their own counts for one', () {
    final alone = [_m('owner', owner: true), _m('member-1')];
    expect(ruleIsShort(_rule(), alone), isFalse);
    final two = [_m('owner', owner: true), _m('admin-a', admin: true)];
    expect(ruleIsShort(_rule(required: 2), two), isTrue);
    expect(ruleIsShort(_rule(required: 2, ownerSelf: true), two), isTrue, reason: 'the administrator may ask too');
    final owners = [_m('owner', owner: true), _m('owner-b', owner: true)];
    expect(ruleIsShort(_rule(required: 2, ownerSelf: true), owners), isFalse);
    expect(ruleIsShort(_rule(required: 2, ownerSelf: true, sequential: true), owners), isTrue);
  });

  test('who decides now: whoever the rule names, and only the owners where it asks for the yes of one', () {
    expect(whoDecides(_rule(), _people), ['owner', 'admin-a', 'admin-b']);
    expect(whoDecides(_rule(ownerRequired: true), _people), ['owner']);
    // a rule for two takes the administrator's yes beside the owner's
    expect(whoDecides(_rule(required: 2, ownerRequired: true), _people), ['owner', 'admin-a', 'admin-b']);
  });

  test('an owner decides their own only when the rule asks for one person and names nobody else', () {
    final alone = [_people.first, _m('member-1')];
    expect(decidesOwnAlone(_rule(), alone, 'owner'), isTrue);
    expect(decidesOwnAlone(_rule(), _people, 'owner'), isFalse, reason: 'an administrator decides beside them');
    expect(decidesOwnAlone(_rule(required: 2), alone, 'owner'), isFalse, reason: 'two people stay two people');
    expect(decidesOwnAlone(_rule(scope: 'listed', listed: ['member-1']), alone, 'member-1'), isFalse);
    expect(decidesOwnAlone(_rule(), [_m('admin-a', admin: true)], 'admin-a'), isFalse, reason: 'only an owner');
    expect(decidesOwnAlone(_rule(), alone, null), isFalse);
  });
}
