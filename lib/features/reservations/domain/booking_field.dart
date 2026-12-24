// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the booking sheet's fields a recording names: the wire the sheet
// reports when a field is committed and the attempt's payload keys on, and
// the key of the control a guide step points at.

/// A field of the booking sheet, as a recording names it.
enum BookingField {
  time('time', 'booking-from-tile'),
  forWhom('for_whom', 'booking-for-member'),
  checkIn('check_in', 'booking-check-in-now'),
  repeat('repeat', 'booking-repeat');

  const BookingField(this.wire, this.anchor);

  /// The name a recording keeps.
  final String wire;

  /// The key of the sheet's control for this field.
  final String anchor;

  /// The key of the control for the field a recording calls [wire].
  static String? controlOf(String wire) => fromWire(wire)?.anchor;

  /// The field [raw] names; null for a name this app does not know.
  static BookingField? fromWire(String? raw) {
    for (final f in values) {
      if (f.wire == raw) return f;
    }
    return null;
  }
}
