// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the tab a class of the person's own list belongs to, and what the person may do with it: a
// booked place is cancelled, a place waited for is given up, an offered place is taken while the offer holds; a class
// that ended, and a state this build does not know, offer nothing. One source shown alone keeps its classes only; a
// host of an older release is not a failure.
import 'package:deskilo/core/data/host_composition.dart';
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/my_sessions_list.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 18, 9);
const _a = PersonalSource(installationId: 'inst-a', workspaceIds: ['ws-1']);
const _b = PersonalSource(installationId: 'inst-b', workspaceIds: ['ws-2']);

MySessionItem _item(String id, SessionBookingState state, {int inHours = 24, DateTime? offeredUntil, String? member}) =>
    MySessionItem(
      id: id,
      workspaceId: 'ws-1',
      workspaceName: 'Pézenas',
      sessionId: 's-$id',
      serviceId: 'yoga',
      serviceName: 'Yoga',
      practitionerName: '',
      roomName: '',
      startsAt: _now.add(Duration(hours: inHours)),
      endsAt: _now.add(Duration(hours: inHours + 1)),
      state: state,
      stateWire: state == SessionBookingState.unknown ? 'paused' : state.wire,
      canCheckIn: false,
      memberId: member,
      offeredUntil: offeredUntil,
    );

void main() {
  test('each state of a class has its tab', () {
    MySessionsTab tab(SessionBookingState s, {int inHours = 24}) => MySessionsTab.of(_item('x', s, inHours: inHours), _now);
    expect(tab(SessionBookingState.booked), MySessionsTab.upcoming);
    expect(tab(SessionBookingState.waiting), MySessionsTab.upcoming);
    expect(tab(SessionBookingState.offered), MySessionsTab.upcoming);
    expect(tab(SessionBookingState.held), MySessionsTab.upcoming);
    expect(tab(SessionBookingState.unknown), MySessionsTab.upcoming, reason: 'kept readable by its time');
    expect(tab(SessionBookingState.booked, inHours: -3), MySessionsTab.past, reason: 'a class that ended');
    expect(tab(SessionBookingState.attended), MySessionsTab.past);
    expect(tab(SessionBookingState.noShow), MySessionsTab.past);
    expect(tab(SessionBookingState.cancelled), MySessionsTab.cancelled);
    expect(tab(SessionBookingState.cancelled, inHours: -30), MySessionsTab.cancelled);
  });

  test('the acts of a class follow its state, and none once it ended or when its state is unknown', () {
    List<MySessionAct> acts(MySessionItem i) => MySessionAct.of(i, _now);
    expect(acts(_item('b', SessionBookingState.booked)), [MySessionAct.cancel]);
    expect(acts(_item('w', SessionBookingState.waiting)), [MySessionAct.giveUp]);
    final holds = _now.add(const Duration(hours: 1));
    expect(acts(_item('o', SessionBookingState.offered, offeredUntil: holds, member: 'm')),
        [MySessionAct.giveUp, MySessionAct.take]);
    expect(acts(_item('o', SessionBookingState.offered, offeredUntil: holds)), [MySessionAct.giveUp],
        reason: 'a host that names no membership offers no taking');
    expect(acts(_item('o', SessionBookingState.offered, offeredUntil: _now, member: 'm')), [MySessionAct.giveUp],
        reason: 'an offer that lapsed is not taken');
    expect(acts(_item('b', SessionBookingState.booked, inHours: 0)), isEmpty,
        reason: 'a class that has begun is no longer cancelled by the person');
    expect(acts(_item('b', SessionBookingState.booked, inHours: -3)), isEmpty);
    expect(acts(_item('u', SessionBookingState.unknown)), isEmpty);
    expect(acts(_item('c', SessionBookingState.cancelled)), isEmpty);
    expect(acts(_item('h', SessionBookingState.held)), isEmpty);
  });

  test('one source shown alone keeps its classes; a host of an older release is not a failure', () {
    final composition = MySessionsComposition([
      HostSlot.firstPage(_a, MySessionsPage(items: [_item('b1', SessionBookingState.booked)], next: null, hasMore: false)),
      const HostSlot.failed(_b, HostReadRefused(HostReadFailure.unsupported)),
    ]);
    final all = MySessionsSelection(composition, tab: MySessionsTab.upcoming, nowOf: (_) => _now);
    expect([for (final e in all.entries) '${e.source}/${e.item.id}'], ['inst-a/b1']);
    expect(all.failed, isEmpty);
    expect(all.sourceOf('inst-a'), _a);
    final alone = MySessionsSelection(composition, tab: MySessionsTab.upcoming, nowOf: (_) => _now, source: 'inst-b');
    expect(alone.entries, isEmpty);
    final outage = MySessionsComposition(const [
      HostSlot.failed(_b, HostReadRefused(HostReadFailure.hostUnavailable)),
    ]);
    expect(MySessionsSelection(outage, tab: MySessionsTab.past, nowOf: (_) => _now).failed, hasLength(1));
  });
}
