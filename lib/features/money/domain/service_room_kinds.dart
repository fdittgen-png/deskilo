// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kinds of rooms a service chooses from, and whether a room in use has the kind it needs: without one an appointment
// finds no free time, while a class can still be held without a room.
import 'service_item.dart';

/// The kinds in the business's list, and the kinds its rooms in use have.
typedef ServiceRoomKinds = ({List<String> listed, Set<String> inUse});

/// What the missing room means for a service.
enum RoomKindUnmet {
  /// An appointment: no time can be booked.
  appointment,

  /// A class or a course: it has no room to be given yet.
  klass,
}

/// What a service of [session] lacks among [kinds]; null when a room in use has its kind, when it asks for none, when it is
/// given online, and when it is no session this app knows.
RoomKindUnmet? roomKindUnmet(ServiceSessionFacts session, ServiceRoomKinds kinds) {
  final asked = session.roomKind.trim().toLowerCase();
  if (asked.isEmpty || session.delivery == ServiceDelivery.online) return null;
  if (kinds.inUse.any((k) => k.trim().toLowerCase() == asked)) return null;
  return switch (session.offeredAs) {
    ServiceOffer.appointment => RoomKindUnmet.appointment,
    ServiceOffer.klass || ServiceOffer.course => RoomKindUnmet.klass,
    ServiceOffer.unknown || null => null,
  };
}
