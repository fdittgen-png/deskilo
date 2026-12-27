// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What spreads the rent of a lease, shown on the lease. The composition root (lib/app) wires the line behind it for whoever may
// read the lease and the cost allocation; with nothing wired, or for anybody else, the lease shows no line.
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The line of one lease, and how it is read again after a bill was linked to the rent or taken from it.
class LeaseRentLine {
  const LeaseRentLine({required this.line, required this.readAgain});

  final Widget Function(String workspaceId, String leaseId) line;
  final void Function(String workspaceId, String leaseId) readAgain;
}

final leaseRentLineProvider = Provider<LeaseRentLine?>((ref) => null);
