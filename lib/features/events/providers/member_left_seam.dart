// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the line that a member left offers. Events do not know the bookings: the app puts in what frees them.
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Builds what is offered for the member with this id and name.
typedef MemberLeftAction = Widget Function(String memberId, String name);

/// The action under the line that a member left; null where the app offers none.
final memberLeftActionProvider = Provider<MemberLeftAction?>((ref) => null, name: 'memberLeftActionProvider');
