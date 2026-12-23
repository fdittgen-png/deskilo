// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a place of a class owes, on its row of the roster and summed above the people, and the three ways the desk settles
// it: a pass the person holds, a pass sold now, an invoice of the class. Shown to whoever the roster tells it (it manages
// the billing or the services); for anybody else there is nothing here, not even a hint. On a phone the ways stand in the
// row's menu, from the medium width on as buttons under the state. A place of a course names the course and its one
// amount, and only an invoice settles it: once, from whichever of its sessions it is done.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/kit/row_menu.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/application/issue_standalone_invoice.dart' show standaloneRefusalKeys;
import '../../money/presentation/widgets/invoice_missing_sales_tax.dart' show invoiceMissingLabel;
import '../../money/providers/credit_providers.dart' show businessChargesVatProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, myPermissionsProvider;
import '../application/place_settle_commands.dart';
import '../domain/roster_payment.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../domain/session_roster.dart';
import '../providers/open_places_providers.dart' show openPlacesProvider;
import '../providers/place_settlement_providers.dart';
import '../providers/session_course_providers.dart' show sessionCoursesProvider;
import '../providers/session_roster_providers.dart';
import 'roster_refusal_text.dart';
import 'session_desk_task_sheets.dart';

/// What paid for a place, in words.
String _paidWords(AppLocalizations l10n, PlacePaidBy paid) => switch (paid.kind) {
  PlacePaidKind.pass => switch (paid.left) {
    final left? => l10n.rosterPaidPassLeft(left),
    null => l10n.rosterPaidPass,
  },
  PlacePaidKind.trial => l10n.rosterPaidTrial,
  PlacePaidKind.membership => l10n.rosterPaidMembership,
  PlacePaidKind.invoice when paid.credited => l10n.rosterPaidInvoiceCredited(paid.number ?? ''),
  PlacePaidKind.invoice => l10n.rosterPaidInvoice(paid.number ?? ''),
  PlacePaidKind.purchase => l10n.rosterPaidOnline,
  PlacePaidKind.other => l10n.rosterPaidOther,
};

/// "2 open · €40.00" above the people of [roster], a course given up and still owed among them; nothing when nothing is
/// open, or when the roster does not say.
class RosterOpenTotal extends StatelessWidget {
  const RosterOpenTotal({required this.roster, super.key});

  final SessionRoster roster;

  @override
  Widget build(BuildContext context) {
    final open = roster.openPayments;
    if (open.isEmpty) return const SizedBox.shrink();
    final total = open.fold(0, (sum, p) => sum + p.openMinor!);
    return Text(
      context.l10n.rosterOpenTotal(
        open.length,
        businessClockFormatOf(context).money(total, currency: open.first.currency),
      ),
      key: const ValueKey('roster-open-total'),
      style: Theme.of(context).textTheme.titleSmall,
    );
  }
}

/// What one person owes or paid on a roster, for a class or a whole course: its line, and what settles it while it is open.
class RosterPlacePayment extends ConsumerWidget {
  /// The payment of [place], a place somebody has.
  RosterPlacePayment({required RosterPlace place, required this.workspaceId, super.key})
    : bookingId = place.bookingId,
      memberId = place.memberId,
      person = place.person,
      payment = place.payment;

  /// The payment of the course [owed], which its person gave up.
  RosterPlacePayment.ofCourse({required CourseOwed owed, required this.workspaceId, super.key})
    : bookingId = owed.bookingId,
      memberId = owed.memberId,
      person = owed.person,
      payment = owed.payment;

  /// The booking it is settled under; for a course any of its bookings settles the whole.
  final String bookingId;
  final String memberId;
  final String person;

  /// What is owed or paid it; null when the roster does not tell this reader.
  final PlacePayment? payment;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payment = this.payment;
    if (payment == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final id = bookingId;
    if (payment.openMinor == null) {
      final paid = payment.paidBy;
      if (paid == null) return const SizedBox.shrink();
      final words = _paidWords(l10n, paid);
      return Text(switch (payment.course) {
        final course? => l10n.rosterCoursePaid(course, words),
        null => words,
      }, key: ValueKey('roster-payment-$id'));
    }
    final passesOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionPasses);
    // a business that charges VAT says that the amount includes it
    final words = Text(
      _openWords(
        l10n,
        businessClockFormatOf(context),
        payment,
        passesOn: passesOn,
        vat: ref.watch(businessChargesVatProvider),
      ),
      key: ValueKey('roster-payment-$id'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
    final actions = _actions(context, ref, payment, passesOn: passesOn);
    if (actions.isEmpty) return words;
    if (WindowClass.of(context) == WindowClass.compact) {
      return RowMenu(
        keyPrefix: 'roster-pay-$id',
        buttonKey: ValueKey('roster-pay-more-$id'),
        fullTarget: true,
        tooltip: l10n.rosterPaymentActions(person),
        actions: actions,
        child: words,
      );
    }
    // the words and what settles them share a line where it is wide enough, so the check-in below stays near
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        words,
        for (final a in actions)
          OutlinedButton(
            key: ValueKey('roster-pay-$id-${a.id}'),
            onPressed: a.onSelected,
            // several rows carry the same buttons: a screen reader hears whose each one is
            child: Text(a.label, semanticsLabel: '${a.label}, $person'),
          ),
      ],
    );
  }

  /// "No pass" only of a person who holds none, in a business that sells passes; else the place is just not paid. A course
  /// is named, with the amount that stands for all of its sessions.
  static String _openWords(
    AppLocalizations l10n,
    AppFormat format,
    PlacePayment p, {
    required bool passesOn,
    required bool vat,
  }) {
    final amount = format.money(p.openMinor!, currency: p.currency);
    final price = vat ? l10n.rosterPriceVat(amount) : amount;
    if (p.course case final course?) return l10n.rosterCourseOpen(course, price);
    return passesOn && !p.passHeld ? l10n.rosterOpenNoPass(price) : l10n.rosterOpenUnpaid(price);
  }

  /// What this person is offered here for [payment]: a pass pays the place of a class, never a course. The server checks
  /// every one of them again.
  List<RowAction> _actions(BuildContext context, WidgetRef ref, PlacePayment payment, {required bool passesOn}) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final ofCourse = payment.course != null;
    final invoices = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing);
    return [
      if (!ofCourse && payment.passHeld)
        RowAction(
          id: 'pass',
          label: l10n.rosterUsePass,
          icon: Icons.confirmation_number_outlined,
          // recorder-key-exempt: the RowMenu, or the button beside, keys this entry <prefix>-<id>
          onSelected: () => _settle(context, ref, SettleHow.pass),
        ),
      if (!ofCourse && deskTasksFor(passesOn: passesOn, held: held).contains(DeskTask.sell))
        RowAction(
          id: 'sell',
          label: deskTaskLabel(l10n, DeskTask.sell),
          icon: Icons.add_card_outlined,
          // recorder-key-exempt: the RowMenu, or the button beside, keys this entry <prefix>-<id>
          onSelected: () => _sell(context, ref),
        ),
      if (invoices && held.contains(WorkspacePermission.issueInvoices))
        RowAction(
          id: 'invoice',
          label: ofCourse ? l10n.rosterCourseCharge : l10n.rosterCharge,
          icon: Icons.receipt_long_outlined,
          // recorder-key-exempt: the RowMenu, or the button beside, keys this entry <prefix>-<id>
          onSelected: () => _settle(context, ref, SettleHow.invoice),
        ),
    ];
  }

  /// Sells a pass, which then pays this place at once when it counts already; one whose invoice is still to be paid
  /// pays it later, and the person is told how.
  Future<void> _sell(BuildContext context, WidgetRef ref) async {
    final sold = await DeskTaskSheet.open(
      context,
      ref,
      task: DeskTask.sell,
      workspaceId: workspaceId,
      customer: DeskCustomer(memberId: memberId, name: person),
    );
    if (sold && context.mounted) await _settle(context, ref, SettleHow.pass, afterSale: true);
  }

  /// Settles the place, or its whole course, says what happened, and reads the roster again whatever it was: only the
  /// server's answer ever says that a place is paid.
  Future<void> _settle(BuildContext context, WidgetRef ref, SettleHow how, {bool afterSale = false}) async {
    final l10n = context.l10n;
    final ofCourse = payment!.course != null;
    final amount = businessClockFormatOf(context).money(payment!.openMinor!, currency: payment!.currency);
    final outcome = await ref.read(placeSettleCommandsProvider).settle(workspaceId, bookingId: bookingId, how: how);
    if (!context.mounted) return;
    switch (outcome) {
      case PlaceSettled(:final paidBy):
        AppSnack.success(
          context,
          paidBy.kind == PlacePaidKind.invoice
              ? l10n.rosterCharged(person, paidBy.number ?? '', amount)
              : l10n.rosterPassUsed(person),
          replace: true,
        );
      case PlaceSettleRefused(:final error) when afterSale && refusalCodeOf(error).code == DkCode.dko03:
        AppSnack.info(context, l10n.rosterPassSoldPays(person), replace: true);
      case PlaceSettleRefused(:final error):
        AppSnack.error(context, _refusalWords(l10n, error, ofCourse: ofCourse));
      case PlaceSettleLost():
        AppSnack.error(
          context,
          ofCourse ? l10n.rosterCourseSettleLost : l10n.rosterSettleLost,
          action: SnackBarAction(
            key: const ValueKey('roster-settle-again'),
            label: l10n.commonRetry,
            // gone when the roster could not be read either: its page then offers its own way to try again
            onPressed: () {
              if (context.mounted) unawaited(_settle(context, ref, how, afterSale: afterSale));
            },
          ),
        );
    }
    ref
      ..invalidate(sessionRosterProvider)
      // the sum the billing is told of on What needs you
      ..invalidate(openPlacesProvider)
      // a place of a course settles the course, on each of its dates
      ..invalidate(sessionCoursesProvider);
  }

  /// An invoice the server could not write says what it misses; every other refusal has its own words.
  static String _refusalWords(AppLocalizations l10n, Object error, {required bool ofCourse}) {
    final missing = standaloneRefusalKeys(error).map((k) => invoiceMissingLabel(l10n, k)).join(', ');
    if (missing.isEmpty) return knownRefusalText(l10n, error) ?? sessionNotDoneText(l10n, error);
    return ofCourse ? l10n.rosterCourseCannotInvoice(missing) : l10n.rosterCannotInvoice(missing);
  }
}
