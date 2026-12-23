// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a place of a class owes, on its row of the roster and summed above the people, and the three ways the desk settles
// it: a pass the person holds, a pass sold now, an invoice of the class. Shown to whoever the roster tells it (it manages
// the billing or the services); for anybody else there is nothing here, not even a hint. On a phone the ways stand in the
// row's menu, from the medium width on as buttons under the state.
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
import '../../workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider, myPermissionsProvider;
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

/// "2 open · €40.00" above the people of [roster]; nothing when no place is open, or when the roster does not say.
class RosterOpenTotal extends StatelessWidget {
  const RosterOpenTotal({required this.roster, super.key});

  final SessionRoster roster;

  @override
  Widget build(BuildContext context) {
    final open = roster.openPlaces.toList();
    if (open.isEmpty) return const SizedBox.shrink();
    final total = open.fold(0, (sum, p) => sum + p.payment!.openMinor!);
    return Text(
      context.l10n.rosterOpenTotal(
        open.length,
        businessClockFormatOf(context).money(total, currency: open.first.payment!.currency),
      ),
      key: const ValueKey('roster-open-total'),
      style: Theme.of(context).textTheme.titleSmall,
    );
  }
}

/// The payment of [place]: its line, and what settles it while it is open.
class RosterPlacePayment extends ConsumerWidget {
  const RosterPlacePayment({required this.place, required this.workspaceId, super.key});

  final RosterPlace place;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payment = place.payment;
    if (payment == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final id = place.bookingId;
    if (payment.openMinor == null) {
      final paid = payment.paidBy;
      return paid == null
          ? const SizedBox.shrink()
          : Text(_paidWords(l10n, paid), key: ValueKey('roster-payment-$id'));
    }
    final passesOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionPasses);
    // a business that charges VAT says that the amount includes it
    final words = Text(
      _openWords(l10n, businessClockFormatOf(context), payment, passesOn: passesOn, vat: ref.watch(businessChargesVatProvider)),
      key: ValueKey('roster-payment-$id'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
    final actions = _actions(context, ref, passesOn: passesOn);
    if (actions.isEmpty) return words;
    if (WindowClass.of(context) == WindowClass.compact) {
      return RowMenu(
        keyPrefix: 'roster-pay-$id',
        buttonKey: ValueKey('roster-pay-more-$id'),
        fullTarget: true,
        tooltip: l10n.rosterPaymentActions(place.person),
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
            child: Text(a.label, semanticsLabel: '${a.label}, ${place.person}'),
          ),
      ],
    );
  }

  /// "No pass" only of a person who holds none, in a business that sells passes; else the place is just not paid.
  static String _openWords(AppLocalizations l10n, AppFormat format, PlacePayment p, {required bool passesOn, required bool vat}) {
    final amount = format.money(p.openMinor!, currency: p.currency);
    final price = vat ? l10n.rosterPriceVat(amount) : amount;
    return passesOn && !p.passHeld ? l10n.rosterOpenNoPass(price) : l10n.rosterOpenUnpaid(price);
  }

  /// What this person is offered here. The server checks every one of them again.
  List<RowAction> _actions(BuildContext context, WidgetRef ref, {required bool passesOn}) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final invoices = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing);
    return [
      if (place.payment!.passHeld)
        RowAction(
          id: 'pass',
          label: l10n.rosterUsePass,
          icon: Icons.confirmation_number_outlined,
          // recorder-key-exempt: the RowMenu, or the button beside, keys this entry <prefix>-<id>
          onSelected: () => _settle(context, ref, SettleHow.pass),
        ),
      if (deskTasksFor(passesOn: passesOn, held: held).contains(DeskTask.sell))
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
          label: l10n.rosterCharge,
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
      customer: DeskCustomer(memberId: place.memberId, name: place.person),
    );
    if (sold && context.mounted) await _settle(context, ref, SettleHow.pass, afterSale: true);
  }

  /// Settles the place, says what happened, and reads the roster again whatever it was: only the server's answer ever
  /// says that a place is paid.
  Future<void> _settle(BuildContext context, WidgetRef ref, SettleHow how, {bool afterSale = false}) async {
    final l10n = context.l10n;
    final amount = businessClockFormatOf(context).money(place.payment!.openMinor!, currency: place.payment!.currency);
    final outcome = await ref
        .read(placeSettleCommandsProvider)
        .settle(workspaceId, bookingId: place.bookingId, how: how);
    if (!context.mounted) return;
    switch (outcome) {
      case PlaceSettled(:final paidBy):
        AppSnack.success(
          context,
          paidBy.kind == PlacePaidKind.invoice
              ? l10n.rosterCharged(place.person, paidBy.number ?? '', amount)
              : l10n.rosterPassUsed(place.person),
          replace: true,
        );
      case PlaceSettleRefused(:final error) when afterSale && refusalCodeOf(error).code == DkCode.dko03:
        AppSnack.info(context, l10n.rosterPassSoldPays(place.person), replace: true);
      case PlaceSettleRefused(:final error):
        AppSnack.error(context, _refusalWords(l10n, error));
      case PlaceSettleLost():
        AppSnack.error(
          context,
          l10n.rosterSettleLost,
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
  static String _refusalWords(AppLocalizations l10n, Object error) {
    final missing = standaloneRefusalKeys(error);
    return missing.isEmpty
        ? knownRefusalText(l10n, error) ?? sessionNotDoneText(l10n, error)
        : l10n.rosterCannotInvoice(missing.map((k) => invoiceMissingLabel(l10n, k)).join(', '));
  }
}
