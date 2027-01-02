// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #842 — a message can point at an alert, at the validation trail of
// one, and at the financial documents people actually argue about. Every
// reference opens the thing it names, and says so plainly when the thing
// is gone: a message keeps its words even when its target does not.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/note_money_records.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/read_failure_words.dart';
import '../../../events/presentation/widgets/event_validation_trail.dart';
import '../../domain/member_note_refs.dart';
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
      final router = GoRouter.of(context);
      // a conversation read in a sheet lies over every page: closed first, so that the alerts are seen
      Navigator.of(context).popUntil((route) => route is! ModalBottomSheetRoute);
      router.go(Routes.messages);
    case NoteRecordKind.validation:
      await showValidationTrailSheet(context, eventId: id);
    case NoteRecordKind.payment:
      // #720 -- the reference carries the payment's month as its id: that
      // month is where the conversation about a payment happens.
      ref.read(noteMoneyRecordsProvider).openPaymentMonth(context, ref, id);
    case NoteRecordKind.invoice:
    case NoteRecordKind.refund:
      // A refund IS a credit note, so it opens as the document it is.
      try {
        await ref.read(noteMoneyRecordsProvider).openInvoice(context, ref, id);
      } on Object catch (e, st) {
        TraceLogger.instance.error('workspace', 'open referenced invoice failed', error: e, stackTrace: st);
        if (context.mounted) {
          showRecordReadFailed(context, e, () => openRecordById(context, ref, kind: kind, id: id));
        }
      }
  }
}

/// #3680 -- a record a reference needs could not be read: the reason, as the
/// read-failure banner words it, with Try again; never an empty answer.
void showRecordReadFailed(BuildContext context, Object error, VoidCallback retry) {
  final l10n = context.l10n;
  AppSnack.error(
    context,
    readFailureWords(l10n, error).text,
    action: SnackBarAction(key: const ValueKey('note-ref-read-retry'), label: l10n.commonRetry, onPressed: retry),
  );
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
          padding: const EdgeInsets.only(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.lg,
          ),
          child: EventValidationTrail(
            key: ValueKey('note-ref-trail-$eventId'),
            eventId: eventId,
          ),
        ),
      ),
    );
