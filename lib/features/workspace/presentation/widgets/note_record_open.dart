// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #842 — a message can point at an alert, at the validation trail of
// one, and at the financial documents people actually argue about. Every
// reference opens the thing it names, and says so plainly when the thing
// is gone: a message keeps its words even when its target does not.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../events/presentation/widgets/event_validation_trail.dart';
import '../../domain/member_note_refs.dart';
import '../../providers/note_money_records.dart';
import '../screens/inbox_screen.dart';

/// The icon a reference of [kind] wears, in the body and in the picker.
IconData noteRecordIcon(NoteRecordKind kind) => switch (kind) {
      NoteRecordKind.alert => Icons.notifications_none,
      NoteRecordKind.validation => Icons.how_to_reg_outlined,
      NoteRecordKind.invoice => Icons.receipt_long_outlined,
      NoteRecordKind.payment => Icons.payments_outlined,
      NoteRecordKind.refund => Icons.undo_outlined,
    };

/// Opens what a `[ref:…]` names, resolving live.
Future<void> openRecordById(
  BuildContext context,
  WidgetRef ref, {
  required NoteRecordKind kind,
  required String id,
}) async {
  switch (kind) {
    case NoteRecordKind.alert:
      openInbox(ref, InboxTab.alerts);
      context.go(Routes.messages);
    case NoteRecordKind.validation:
      await showValidationTrailSheet(context, eventId: id);
    case NoteRecordKind.payment:
      // #720 -- the reference carries the payment's month as its id: that
      // month is where the conversation about a payment happens.
      ref.read(noteMoneyRecordsProvider).openPaymentMonth(context, ref, id);
    case NoteRecordKind.invoice:
    case NoteRecordKind.refund:
      // A refund IS a credit note, so it opens as the document it is.
      await ref.read(noteMoneyRecordsProvider).openInvoice(context, ref, id);
  }
}

/// The decision trail of one event, on its own, because that is what the
/// reference promised to open.
Future<void> showValidationTrailSheet(
  BuildContext context, {
  required String eventId,
}) =>
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, 0, AppSpacing.md, AppSpacing.lg),
          child: EventValidationTrail(
            key: ValueKey('note-ref-trail-$eventId'),
            eventId: eventId,
          ),
        ),
      ),
    );
