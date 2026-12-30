// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2553 C3 -- View, Cancel and Check in from a row of My reservations, each
// through the host the row was read from: that source's own verified
// client (the same resolver the read uses), never the selected workspace's.
// View reads the booking again with the strict page adapter, narrowed to
// its workspace and its start; Cancel and Check in call the host's own
// commands with the booking's id. A host without the command is the typed
// refusal; any other answer of the host comes through unchanged, so the
// row says the host's own reason. Nothing is retried with a fresh id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/business_date_gate.dart' show callsOfBusiness;
import '../../../core/backend/context_clients.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/host_read_rpc.dart';
import '../../money/data/supabase_rental_charge_repository.dart' show rentalChargesInvoicedRpc;
import '../domain/my_reservations.dart';
import 'reservation_refusal_boundary.dart';

class HostMyReservationActions implements MyReservationActions {
  const HostMyReservationActions({required this.pages, required this.hostOf});

  /// The strict read, the one My reservations pages through.
  final MyReservationsRepository pages;

  /// The verified host of a source, with its own client.
  final Future<ResolvedWorkspaceHost> Function(MyReservationsSource source) hostOf;

  @override
  Future<MyReservationItem> view(
    MyReservationsSource source,
    MyReservationItem item,
  ) async {
    final page = await pages.page(source, myReservationLookup(item));
    for (final found in page.items) {
      if (found.id == item.id) return found;
    }
    throw MyReservationsRefused(MyReservationsFailure.gone, detail: item.id);
  }

  @override
  Future<void> cancel(MyReservationsSource source, MyReservationItem item) =>
      callsOfBusiness(item.workspaceId, () => _command(source, 'cancel_reservation', item.id));

  @override
  Future<void> checkIn(MyReservationsSource source, MyReservationItem item) =>
      callsOfBusiness(item.workspaceId, () => _command(source, 'check_in_reservation', item.id));

  Future<void> _command(
    MyReservationsSource source,
    String command,
    String reservationId,
  ) async {
    final host = await verifiedPersonalHost(hostOf, source);
    try {
      // A coded answer of the host becomes the typed refusal the card reads, through the one
      // conversion of the booking writes; a transport fault stays what it is.
      await asReservationRefusal(() async {
        try {
          await host.client.rpc<Object?>(command, params: {'p_reservation_id': reservationId});
        } on PostgrestException catch (e, st) {
          // trace-exempt: an older host without the command is typed; every other answer is
          // the host's own reason, rethrown for the conversion.
          if (e.code != PgCode.pgrstFunctionNotFound) rethrow;
          Error.throwWithStackTrace(
            MyReservationsRefused(MyReservationsFailure.unsupported, detail: e.message),
            st,
          );
        }
      });
    } finally {
      host.lease?.release();
    }
  }

  @override
  Future<String?> invoiceOf(MyReservationsSource source, MyReservationItem item) async {
    final host = await verifiedPersonalHost(hostOf, source);
    try {
      final answer = await host.client.rpc<Object?>(
        rentalChargesInvoicedRpc,
        params: {'p_workspace_id': item.workspaceId, 'p_reservation_ids': [item.id]},
      );
      final charges = JsonReader.of(answer, context: 'the invoice of a booking').raw('charges');
      if (charges is! List || charges.isEmpty) return null;
      return JsonReader.of(charges.first, context: 'the invoice of a booking').string('invoice_number');
    } finally {
      host.lease?.release();
    }
  }
}
