// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #718 -- every row of the calendar leads somewhere: the reservation, the conversation, the alert or the
// decision's trail, the classes, the month on the Money tab, the invoice. #4746 -- apart from the hub's state:
// a mixin of the hub's State, as the opening was a method of it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/navigation/list_detail_route.dart';
import '../../../../../core/navigation/routes.dart';
import '../../../../../core/time/business_calendar.dart';
import '../../../../money/domain/money_face.dart';
import '../../../../money/presentation/invoice_actions.dart' show workspaceIsEu;
import '../../../../money/presentation/widgets/invoice_detail_sheet.dart';
import '../../../../money/providers/money_face_controller.dart';
import '../../../../money/providers/money_focus_controller.dart';
import '../../../../money/providers/money_providers.dart';
import '../../../../reservations/presentation/widgets/reference_open.dart' show openReservationById;
import '../../../../workspace/presentation/widgets/conversation_thread.dart';
import '../../../../workspace/presentation/widgets/note_record_open.dart';

mixin CalendarItemOpening<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Opens [item]'s source. An alert shows the calendar's Alerts view ([showAlerts]); an invoice asks the
  /// workspace's [country] once the invoice is found.
  Future<void> openCalendarItem(
    CalendarItem item, {
    required VoidCallback showAlerts,
    required String Function() country,
  }) async {
    switch (item.link) {
      case ReservationLink(:final id):
        // over the calendar, so that closing it gives the calendar back
        await openReservationById(context, ref, id);
      case ConversationLink(:final id):
        await showConversationThread(context, ref, conversationId: id);
      case EventLink(:final id):
        // #843 — a validation row promised a decision, so it opens the trail, not the feed the
        // alert lives in.
        if (item.kind == CalendarKind.validation) {
          await showValidationTrailSheet(context, eventId: id);
          return;
        }
        // Alerts live in the calendar now: show them there.
        showAlerts();
      case SessionLink(:final id, roster: true): // whoever leads the class opens who comes
        unawaited(context.push(Routes.sessionRosterOf(id)));
      case SessionLink(staff: true):
        // the classes are a tab of the same calendar, not a page on top of it
        context.go(Routes.calendarSessionsOn(businessDayOf(ref.read(businessCalendarProvider), item.at)));
      case SessionLink(:final id):
        unawaited(context.push('${Routes.sessionBooking}?session=$id'));
      case ProjectLink(:final id, :final milestones): // the project's page, where the piece of work or the milestone stands
        openRecordFrom(context, Routes.moneyProject(id, tab: milestones ? ProjectTab.milestones : ProjectTab.work));
      case MemberTimeLink(): // a member's own work: the page where they record it
        unawaited(context.push(Routes.memberTime));
      case LedgerLink(:final period):
        // #720 — a payment lands on the Payments face of that month.
        ref.read(moneyFaceControllerProvider.notifier).show(MoneyFace.payments);
        ref.read(moneyFocusControllerProvider.notifier).setPeriod(period);
        context.go(Routes.money);
      case InvoiceLink(:final id):
        final invoices = await ref.read(shownInvoicesReadProvider);
        final invoice = invoices.where((i) => i.id == id).firstOrNull;
        if (invoice == null || !mounted) return;
        final matches = ref.read(invoiceMatchesProvider).value ?? const {};
        await showInvoiceDetailSheet(
          context,
          ref: ref,
          view: InvoiceDetailView(
            invoice: invoice,
            match: matches[invoice.id],
            canIssue: mayIssueInvoices(ref),
            isEu: workspaceIsEu(ref, country()),
          ),
        );
      case null:
        break;
    }
  }
}
