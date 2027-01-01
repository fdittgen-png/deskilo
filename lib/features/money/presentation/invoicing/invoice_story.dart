// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What happened to an invoice, as dated lines: issued, seen in the customer's
// account, sent by e-mail, due, reminded, paid or cancelled, and what is
// awaited now. It says only what the app read: who has an account comes from
// the members, what left by e-mail from the server's rows.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/story.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart';
import '../../domain/invoice_due.dart';
import '../../domain/invoice_mail.dart';
import '../../providers/invoice_mail_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../dunning_hold_actions.dart';
import 'invoice_write_off_offer.dart';

/// A story line with the day it is placed by; no day for one that has none. [at] is the moment it happened, for a line known
/// by the hour: it orders two lines of one day.
@immutable
class _Dated {
  const _Dated(this.text, {this.on, this.at});

  final String text;
  final DateTime? on;
  final DateTime? at;

  /// Whether it is told after [other]: it is of a later day, or of the same day and known to be later.
  bool isAfter(_Dated other) {
    final (hour, otherHour, day, otherDay) = (at, other.at, on, other.on);
    if (hour != null && otherHour != null) return hour.isAfter(otherHour);
    return day != null && otherDay != null && day.isAfter(otherDay);
  }
}

/// The story of one invoice on its page.
class InvoiceStory extends ConsumerWidget {
  const InvoiceStory({
    super.key,
    required this.invoice,
    required this.receivable,
    required this.today,
    this.heldReason,
    this.cancelledAt,
    this.replacedBy,
  });

  final Invoice invoice;
  final Receivable receivable;

  /// The business's calendar day.
  final DateTime today;

  /// Why its reminders are on hold; null when no reason is known.
  final String? heldReason;

  /// The moment it was cancelled, and the number of the invoice that replaced it.
  final DateTime? cancelledAt;
  final String? replacedBy;

  /// Whether the customer signs in to this business: false for one without an
  /// account, null while the members are unread or when the membership has
  /// ended or not begun. Null claims nothing.
  bool? _hasAccount(WidgetRef ref) {
    final read = ref.watch(workspaceMembersProvider);
    // #4414 kept: a sentence the page leaves out while the members are unknown; the list of members says its own failure
    final members = read.hasError ? null : read.value;
    final member = members?.withCustomers.where((m) => m.id == invoice.memberId).firstOrNull;
    if (member == null) return null;
    if (member.isManaged) return false;
    return member.status == MemberStatus.active ? true : null;
  }

  /// What the server says of the invoice's e-mails; null while the feature is
  /// off, or while the answer is not there or could not be read.
  InvoiceMailView? _mail(WidgetRef ref) {
    if (!featureOn(
      ref.watch(enabledFeatureKeysProvider),
      invoiceEmailKey,
      byDefault: false,
    )) {
      return null;
    }
    final read = ref.watch(
      invoiceMailViewProvider((
        workspaceId: invoice.workspaceId,
        invoiceId: invoice.id,
      )),
    );
    // #4414 kept: unread, the page claims neither that an e-mail left nor that none did
    return read.hasError ? null : read.value;
  }

  /// Whether it is certain that no e-mail left: nothing left, no attempt waits
  /// for a decision, and the server does not say that the feature is off.
  static bool _neverMailed(InvoiceMailView? mail) =>
      mail != null &&
      mail.reason != InvoiceMailUnavailable.featureOff &&
      !mail.sends.any((s) => s.left || s.awaitsDecision);

  /// The first e-mail that left, and the last one when it was sent again.
  List<_Dated> _mailed(
    AppLocalizations l,
    InvoiceMailView? mail,
    DateTime Function(DateTime) dayOf,
  ) {
    // Newest first, as the server lists them.
    final left = [...?mail?.sends.where((s) => s.left)];
    if (left.isEmpty) return const [];
    _Dated told(String text, InvoiceMailSend send) {
      final at = send.finishedAt ?? send.createdAt;
      return _Dated(text, on: at == null ? null : dayOf(at), at: at);
    }

    return [
      told(l.invoicePageStoryMailed, left.last),
      if (left.length > 1) told(l.invoicePageStoryMailedAgain, left.first),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final r = receivable;
    final dates = appFormatOf(context).dates(DateShape.monthDay);
    String day(DateTime? d) => d == null ? '' : dates.format(d);
    final reminder = ref.watch(invoiceRemindersProvider).value?[r.invoiceId];
    final dayOf = ref.watch(invoicingBusinessProvider).dayOf;
    final account = _hasAccount(ref);
    final mail = _mail(ref);
    final unsent = r.isOutstanding && account == false && _neverMailed(mail);
    final lines = <_Dated>[
      _Dated(
        unsent ? l.invoicePageStoryNotMailed : l.journeyStepIssued,
        on: r.issuedOn,
      ),
      if (account ?? false)
        _Dated(l.invoicePageStoryAccount(r.customerName)),
      if (r.isLateOn(today) && r.dueOn != null)
        _Dated(l.invoicePageStoryDue, on: r.dueOn),
      for (var k = 1; k <= r.remindersSent; k++)
        _Dated(
          l.invoicePageStoryReminder(k),
          // The last reminder's day is recorded; the earlier ones are counted.
          on: k == r.remindersSent ? reminder?.last : null,
        ),
      if (r.paymentDeclared)
        _Dated(l.invoicePageStoryDeclared(r.customerName), on: r.declaredOn),
      if (r.paidOn != null) _Dated(l.invoicePageStoryPaid, on: r.paidOn),
      // A cancellation ends the story, dated, saying how it ended.
      if (cancelledAt case final cancelled?)
        _Dated(
          switch (replacedBy) {
            null => l.invoicePageCancelledNotReplaced,
            final number => l.invoicePageCancelledReplaced(number),
          },
          on: dayOf(cancelled),
          at: cancelled,
        ),
    ];
    // An e-mail stands before the first line that came after it: one sent
    // again after a reminder is told after it.
    for (final sent in _mailed(l, mail, dayOf)) {
      final later = lines.indexWhere(
        (line) => line.isAfter(sent),
        1, // never before the day it was issued
      );
      lines.insert(later < 0 ? lines.length : later, sent);
    }
    return Story(
      lines: [for (final line in lines) (text: line.text, when: day(line.on))],
      now: _nowOf(l, day, held: _heldByPayment(ref, l)),
    );
  }

  /// What a payment that waits holds back, in words: the first payment of the invoice, or a further one. Null when none
  /// waits.
  String? _heldByPayment(WidgetRef ref, AppLocalizations l) => firstPaymentWaits(ref, invoice)
      ? l.invoicePageNowPaymentWaits
      : furtherPaymentWaits(ref, invoice)
      ? l.invoicePageNowPartWaits
      : null;

  /// What is awaited and its day: today for what waits now, the due day for a
  /// payment not due yet. Null when the story has ended. [held] says that a payment waits, which holds the reminders and
  /// the write-off.
  StoryLine? _nowOf(AppLocalizations l, String Function(DateTime?) day, {required String? held}) {
    final r = receivable;
    StoryLine waits(String text) => (text: text, when: l.invoicePageToday);
    if (r.stage == ReceivableStage.refundOwed) {
      return waits(
        r.awaitingSecondApproval
            ? l.invoicePageNowApproval
            : l.invoicePageNowRefund,
      );
    }
    if (!r.isOutstanding) return null;
    if (r.eInvoiceRejected) return waits(l.invoicePageNowRejected);
    if (r.paymentDeclared) return waits(l.invoicePageNowDeclared);
    if (r.awaitingSecondApproval) return waits(held ?? l.invoicePageNowApproval);
    if (r.paymentToMatch) return waits(l.invoicePageNowToMatch);
    if (r.awaitingCustomerConfirmation) return waits(l.invoicePageNowCustomer);
    if (r.onHold) {
      // On hold, and why: the reason the issuer gave.
      return waits(
        switch (heldReason) {
          null => l.invoicePageNowHold,
          final reason => l.invoiceHeldNote(dunningHoldReasonLabel(l, reason)),
        },
      );
    }
    if (r.isLateOn(today)) {
      if (r.remindersExhausted) {
        // Write-off is named only where More offers it.
        return waits(
          invoiceWriteOffOffered(r)
              ? l.invoicePageNowEveryReminder
              : l.invoicePageNowEveryReminderNoWriteOff,
        );
      }
      if (r.reminderDueLevel case final level?) {
        return waits(l.invoicePageNowReminder(level));
      }
      return waits(l.invoicePageNowWaiting);
    }
    final due = r.dueOn;
    if (due == null) return waits(l.invoicePageNowWaiting);
    if (dueStateOn(due, today) == DueState.dueToday) {
      return waits(l.invoicingStatusDueToday);
    }
    // A day ahead stands with that day: nothing is awaited before it.
    return (text: l.invoicePageNowDue(day(due)), when: day(due));
  }
}
