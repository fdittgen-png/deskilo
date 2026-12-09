// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #687 — the rules a seat tap follows, apart from its sheets: who staff may
// act for, and which members the "Book for" picker lists.
import 'package:deskilo/features/reservations/presentation/seat_tap/seat_tap_rules.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

Member _member(String id, MemberStatus status) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'u-$id',
  isAdmin: false,
  isOwner: false,
  status: status,
);

void main() {
  test('staff act for others only while bookForOthers is on', () {
    expect(
      mayActForOthers({WorkspaceFeature.bookForOthers}, staff: true),
      isTrue,
    );
    expect(
      mayActForOthers({WorkspaceFeature.bookForOthers}, staff: false),
      isFalse,
    );
    expect(mayActForOthers(const {}, staff: true), isFalse);
  });

  test('the Book-for picker lists the active members with their names, '
      'and nobody when no one may be booked for', () {
    final members = [
      _member('m1', MemberStatus.active),
      _member('m2', MemberStatus.paused),
      _member('m3', MemberStatus.active),
    ];
    expect(bookingCandidatesOf(members, {'m1': 'Ada'}, mayActForOthers: true), [
      (id: 'm1', name: 'Ada'),
      (id: 'm3', name: ''),
    ]);
    expect(
      bookingCandidatesOf(members, {'m1': 'Ada'}, mayActForOthers: false),
      isEmpty,
    );
  });
}
