// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of an order's header that live in the revision's header store:
// one list, drawn by the order editor under the document's own fields, so a
// later header field is one entry here and one key on the server, not a new
// layout. No field is in the list yet.
import 'package:flutter/material.dart';

import '../../domain/customer_order.dart';

/// One field of the order's header store, as the editor draws it. A field reads
/// its key from the header and hands back the header with its new value.
abstract interface class _OrderHeaderField {
  /// The field for [header]: [onChanged] takes the header with this field's
  /// new value; while [locked] (a save is running) it takes no input.
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
  });
}

/// The header fields the editor offers, in the order it draws them; a field is
/// a class of this file implementing [_OrderHeaderField].
const List<_OrderHeaderField> _fields = [];

/// The header store's fields of the draft being edited, one under the other;
/// nothing at all while the list holds none.
class OrderHeaderFields extends StatelessWidget {
  const OrderHeaderFields({super.key, required this.header, required this.onChanged, required this.locked});

  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;
  final bool locked;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final field in _fields)
        // recorder-key-exempt: each field draws its own control, keyed by the field
        field.build(context, header: header, onChanged: onChanged, locked: locked),
    ],
  );
}
