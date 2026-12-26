// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In the details of a room hired for own clients, for whoever issues invoices: the customer who pays, and the invoice made
// now instead of at its usual time. What holds the invoice back is said with the way to put it right; once it is made its
// number stands here and opens it.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/standalone_invoice.dart' show StandaloneIssued;
import '../../../money/presentation/widgets/command_unknown_dialog.dart';
import '../../../money/providers/invoice_book_providers.dart' show invoicesProvider;
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../../domain/session_room_hire.dart';
import '../../domain/session_room_reservations.dart';
import '../../providers/session_room_hire_providers.dart';
import '../../providers/session_room_reservation_providers.dart' show sessionRoomHoldsProvider;
import '../session_room_hire_words.dart';
import 'session_room_hire_customer_card.dart';

/// Who pays for [hold] and its invoice. Nothing for whoever does not issue invoices, or for a room not hired.
class RoomHireInvoicing extends ConsumerStatefulWidget {
  const RoomHireInvoicing({required this.workspaceId, required this.hold, required this.details, super.key});

  final String workspaceId;
  final RoomHold hold;
  final RoomHoldDetails details;

  @override
  ConsumerState<RoomHireInvoicing> createState() => _RoomHireInvoicingState();
}

class _RoomHireInvoicingState extends ConsumerState<RoomHireInvoicing> {
  bool _busy = false;

  /// The invoice made here, or found on asking.
  StandaloneIssued? _issued;

  /// Why the last try made none, in words.
  String? _problem;

  ({String workspaceId, String reservationId}) get _of =>
      (workspaceId: widget.workspaceId, reservationId: widget.details.reservationId);

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final practitionerId = details.practitionerId;
    final held = ref.watch(myPermissionsProvider);
    if (!details.forHire ||
        practitionerId == null ||
        !ref.watch(roomsHiredOutProvider) ||
        !held.contains(WorkspacePermission.issueInvoices)) {
      return const SizedBox.shrink();
    }
    final reads = widget.hold.mine || held.contains(WorkspacePermission.viewFinances);
    final record = reads
        ? switch (ref.watch(roomHireRecordProvider(_of))) {
            AsyncData(:final value) => value,
            _ => null,
          }
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        SessionRoomHireCustomerCard(
          workspaceId: widget.workspaceId,
          practitionerId: practitionerId,
          name: details.practitioner,
        ),
        ..._invoice(context.l10n, record, due: switch (details.hire) {
          _ when reads => _due(record),
          // told by the server, and nothing is asked again
          final hire? => hire == RoomHireState.due,
          null => _over && _priced(),
        }),
      ],
    );
  }

  /// Whether the reservation took place: its hire is owed from then on.
  bool get _over =>
      widget.details.state == RoomReservationState.reserved &&
      !widget.details.endsAt.isAfter(ref.watch(clockProvider).now());

  /// Whether [record] owes something that is on no invoice yet.
  bool _due(RoomHireRecord? record) => switch (record) {
    null => false,
    RoomHireRecord(:final charge?) => charge.invoiceNumber == null,
    RoomHireRecord(:final terms) => terms != null && _over,
  };

  /// Whether a price applies, for a reader who may not know which. The server says when it is on an invoice already.
  bool _priced() => switch (ref.watch(roomHireQuoteProvider((
    workspaceId: widget.workspaceId,
    roomId: widget.hold.roomId,
    from: widget.details.startsAt,
    to: widget.details.endsAt,
    practitionerId: null,
    reservationId: widget.details.reservationId,
  )))) {
    AsyncData(value: RoomHireHidden() || RoomHirePriced()) => true,
    _ => false,
  };

  /// The invoice it is on, or the way to make it while it is [due].
  List<Widget> _invoice(AppLocalizations l10n, RoomHireRecord? record, {required bool due}) {
    final charge = record?.charge;
    if (_issued?.invoiceId ?? charge?.invoiceId case final invoiceId?) {
      return [
        // whoever reads the price reads the number with it, above
        if ((charge?.invoiceNumber, _issued?.number) case (null, final number?))
          Text(l10n.sessionRoomHireInvoice(number), key: const ValueKey('room-hold-invoice-number')),
        TextButton.icon(
          key: const ValueKey('room-hold-invoice-open'),
          icon: const Icon(Icons.receipt_long_outlined),
          onPressed: () => _openInvoice(invoiceId),
          label: Text(l10n.sessionRoomHireInvoiceOpen),
        ),
      ];
    }
    if (record == null && widget.details.hire == RoomHireState.invoiced) {
      return [Text(l10n.sessionRoomHireInvoiced, key: const ValueKey('room-hold-invoiced'))];
    }
    if (!due) return const [];
    final problem = _problem ?? switch (charge?.heldReason) {
      final facts? => roomHireHeldWords(l10n, facts),
      null => null,
    };
    return [
      const FormGap(),
      // the hire is owed all the same; only its invoice needs the invoices to customers
      NeedsFunction(
        function: NeededFunction.customerInvoices,
        align: CrossAxisAlignment.stretch,
        button: (context, {required ready}) => FilledButton.icon(
          key: const ValueKey('room-hold-invoice-now'),
          icon: const Icon(Icons.receipt_long_outlined),
          onPressed: _busy || !ready ? null : _invoiceNow,
          label: Text(l10n.sessionRoomHireInvoiceNow),
        ),
      ),
      Text(l10n.sessionRoomHireInvoiceNowHint, style: Theme.of(context).textTheme.bodySmall),
      if (problem != null)
        Text(
          problem,
          key: const ValueKey('room-hold-invoice-problem'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ];
  }

  /// Leaves the reservation for its invoice.
  void _openInvoice(String invoiceId) {
    final under = Navigator.of(context)..pop();
    openRecordOver(under.context, Routes.invoice(invoiceId));
  }

  /// Makes the invoice; an answer that was lost is looked for before anything else is offered.
  Future<void> _invoiceNow() async {
    final l10n = context.l10n;
    final commands = ref.read(sessionRoomHireCommandsProvider);
    final (:workspaceId, :reservationId) = _of;
    setState(() {
      _busy = true;
      _problem = null;
    });
    StandaloneIssued? issued;
    String? problem;
    switch (await commands.invoice(workspaceId, reservationId)) {
      case CommandDone(:final value):
        issued = value;
      case CommandRefused(:final refusal):
        // switched off meanwhile: the button says so itself, and an error beside it would say it twice
        final off = mounted && await neededFunctionWentOff(ref, NeededFunction.customerInvoices);
        problem = off ? null : _refusedWords(l10n, refusal);
      case CommandUnreached():
        if (!mounted) return;
        issued = await showCommandUnknownDialog<StandaloneIssued>(
          context,
          body: l10n.invoiceIssueUnknownBody,
          check: () => commands.look(workspaceId, reservationId),
        );
        if (issued == null) problem = l10n.sessionRoomHireInvoiceLost;
      case CommandHeld():
        problem = l10n.sessionRoomHireInvoiceFailed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _issued = issued;
      _problem = problem;
    });
    ref
      ..invalidate(roomHireRecordProvider(_of))
      ..invalidate(sessionRoomHoldsProvider)
      ..invalidate(invoicesProvider);
  }

  /// Why the server made no invoice: what it lacks, or the refusal's own words.
  static String _refusedWords(AppLocalizations l10n, Refusal refusal) => switch (refusal) {
    Refusal(code: DkCode.dki01, details: final facts?) when facts.isNotEmpty => roomHireHeldWords(l10n, facts),
    _ => knownRefusalText(l10n, refusal) ?? causeUnknown(l10n, l10n.sessionRoomHireInvoiceFailed),
  };
}
