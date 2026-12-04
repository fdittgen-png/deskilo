// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- how a service is offered as a session (`services.offered_as`, 1065): as a class, an appointment or a
// course, with a usual capacity, a level, the kind of room it needs and its delivery. A service not offered as one carries
// [ServiceSessionFacts.none]. A value a newer server sends reads as `unknown` and is never written back on a guess.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// How a service is offered as a session.
enum ServiceOffer {
  klass('class'),
  appointment('appointment'),
  course('course'),

  /// A way a newer server offers it: shown as not known, never written.
  unknown('');

  const ServiceOffer(this.wire);
  final String wire;

  /// The offer [wire] names; null for a service not offered as a session.
  static ServiceOffer? of(String? wire) => wire == null
      ? null
      : values.firstWhere((o) => o != unknown && o.wire == wire, orElse: () => unknown);
}

/// Where a session of the service takes place.
enum ServiceDelivery {
  onSite('on_site'),
  online('online'),

  /// A delivery a newer server names.
  unknown('');

  const ServiceDelivery(this.wire);
  final String wire;

  static ServiceDelivery? of(String? wire) => wire == null
      ? null
      : values.firstWhere((d) => d != unknown && d.wire == wire, orElse: () => unknown);
}

/// The session columns of a service.
@immutable
class ServiceSessionFacts {
  const ServiceSessionFacts({this.offeredAs, this.usualCapacity, this.level = '', this.roomKind = '', this.delivery});

  static const none = ServiceSessionFacts();

  /// The bound 1065 checks on `services.usual_capacity`.
  static const int maxUsualCapacity = 1000;

  /// The bound 1065 checks on `services.level` and `services.room_kind`.
  static const int labelMaxLength = 40;

  factory ServiceSessionFacts.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'services');
    return ServiceSessionFacts(
      offeredAs: ServiceOffer.of(r.stringOrNull('offered_as')),
      usualCapacity: r.intOrNull('usual_capacity'),
      level: r.stringOr('level'),
      roomKind: r.stringOr('room_kind'),
      delivery: ServiceDelivery.of(r.stringOrNull('delivery')),
    );
  }

  /// null: not offered as a session.
  final ServiceOffer? offeredAs;
  final int? usualCapacity;

  /// '' = none.
  final String level;

  /// '' = any room.
  final String roomKind;
  final ServiceDelivery? delivery;

  bool get offered => offeredAs != null;

  /// The columns of public.services (1065); '' is stored as null. An unknown value is never written: the row keeps its own.
  Map<String, Object?> toRow() => {
        if (offeredAs != ServiceOffer.unknown) 'offered_as': offeredAs?.wire,
        'usual_capacity': offered ? usualCapacity : null,
        'level': offered && level.trim().isNotEmpty ? level.trim() : null,
        'room_kind': offered && roomKind.trim().isNotEmpty ? roomKind.trim() : null,
        if (delivery != ServiceDelivery.unknown) 'delivery': offered ? delivery?.wire : null,
      };

  @override
  bool operator ==(Object other) =>
      other is ServiceSessionFacts &&
      other.offeredAs == offeredAs &&
      other.usualCapacity == usualCapacity &&
      other.level == level &&
      other.roomKind == roomKind &&
      other.delivery == delivery;

  @override
  int get hashCode => Object.hash(offeredAs, usualCapacity, level, roomKind, delivery);
}
