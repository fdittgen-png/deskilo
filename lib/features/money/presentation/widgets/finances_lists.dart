// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Finances, what stands under the narrowing: my documents still open, under what has to be done about them; the
// settled ones, my payments and the reminders I got, each under its month. A development space's documents come after mine,
// under a heading of their own, and are never counted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/operation_context.dart' show WorkspaceTarget;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/account_activity.dart';
import '../../domain/finance_filter.dart';
import '../../domain/finance_overview.dart';
import '../../providers/account_activity_providers.dart';
import '../my_finances_open.dart';
import '../screens/my_finances_screen.dart' show accountActivityPage;
import 'dev_label.dart';
import 'finance_document_views.dart';
import 'host_activity.dart' show paymentDescription;
import 'host_payment_pages.dart';
import 'my_finances_parts.dart';

/// One list of my finances: pulled down, it is read again, and where all of it was read stands quietly at its end.
class FinancesList extends StatelessWidget {
  const FinancesList({super.key, required this.overview, required this.onRefresh, required this.children});

  /// Everything read, before any filter.
  final FinanceOverview overview;
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: MePage.listPadding(context),
      children: [...children, FinancesCoverage(overview: overview)],
    ),
  );
}

/// An empty list: complete only when every source answered (#3682).
Widget _nothing(BuildContext context, String key, IconData icon, String none, {required bool partial}) => MeNothing(
  key: ValueKey(key),
  icon: icon,
  text: partial ? context.l10n.financesNothingSoFar : none,
);

/// [things], newest first, each month of theirs under its name.
List<Widget> _byMonth<T>(
  BuildContext context,
  Iterable<T> things, {
  required DateTime Function(T) at,
  required Widget Function(T) entry,
}) {
  final format = personalFormatOf(context), month = format.dates(DateShape.monthYear);
  (int, int)? under;
  final list = <Widget>[];
  for (final thing in things) {
    final day = format.wall(at(thing)), of = (day.year, day.month);
    if (of != under) list.add(MeHeading(month.format(day)));
    under = of;
    list.add(entry(thing));
  }
  return list;
}

/// My documents and reminders as the entries of a [FinancesList].
@immutable
class FinancesEntries {
  const FinancesEntries({
    required this.mine,
    required this.tests,
    required this.nowOf,
    required this.acts,
    required this.roomy,
    required this.partial,
    required this.openReminder,
  });

  /// What the page keeps of my documents, and those of development spaces.
  final FinanceOverview mine;
  final FinanceOverview tests;
  /// The present moment of a business: the date chosen for a test business, else real time.
  final DateTime Function(String businessId) nowOf;
  final FinanceActs acts;
  final bool roomy;

  /// Whether a source has not answered: an empty list is then not "none".
  final bool partial;
  final void Function(FinanceReminder reminder, WorkspaceTarget target) openReminder;

  /// What is late first, then what is still to pay, what a business has yet to confirm, and what it holds for me.
  List<Widget> outstanding(BuildContext context) {
    final l10n = context.l10n, open = newestFirst(mine.outstanding);
    final late = <FinanceInvoice>[], toPay = <FinanceInvoice>[], confirming = <FinanceInvoice>[], credit = <FinanceInvoice>[];
    for (final i in open) {
      (i.isCreditNote ? credit : !i.toPay ? confirming : i.overdueAt(nowOf(i.networkId)) ? late : toPay).add(i);
    }
    return [
      if (open.isEmpty)
        _nothing(
          context,
          'finances-outstanding-empty',
          Icons.check_circle_outline,
          // what is open as a customer stands below: the sentence is about this list only
          mine.billed.any((i) => i.toPay && !i.isCreditNote) ? l10n.financesNothingOwedAsMember : l10n.financesNothingOwed,
          partial: partial,
        ),
      for (final (name, documents) in [
        (l10n.meOverviewAttentionOverdue, late),
        (l10n.cashHubToPay, toPay),
        (l10n.financesBeingValidated, confirming),
        (l10n.financesYourCredit, credit),
      ])
        if (documents.isNotEmpty) ...[MeHeading(name), for (final i in documents) _document(i)],
      if (tests.outstanding.isNotEmpty) ...[
        const FinancesDevSection(),
        for (final i in newestFirst(tests.outstanding)) _document(i, isTest: true),
      ],
    ];
  }

  List<Widget> paid(BuildContext context) {
    List<Widget> settled(FinanceOverview of, {bool isTest = false}) => _byMonth(
      context,
      newestFirst(of.paid),
      at: (i) => i.issuedAt,
      entry: (i) => _document(i, isTest: isTest, dated: true),
    );
    return [
      if (mine.paid.isEmpty)
        _nothing(
          context,
          'finances-paid-empty',
          Icons.receipt_long_outlined,
          context.l10n.financesNothingPaid,
          partial: partial,
        ),
      ...settled(mine),
      if (tests.paid.isNotEmpty) ...[const FinancesDevSection(), ...settled(tests, isTest: true)],
    ];
  }

  List<Widget> reminders(BuildContext context) {
    List<Widget> got(FinanceOverview of, {bool isTest = false}) => _byMonth(
      context,
      of.reminders,
      at: (r) => r.sentAt,
      entry: (r) => _reminder(context, r, isTest: isTest),
    );
    return [
      if (mine.reminders.isEmpty && tests.reminders.isEmpty)
        _nothing(
          context,
          'finances-reminders-empty',
          Icons.notifications_none_outlined,
          context.l10n.financesNoReminders,
          partial: partial,
        ),
      ...got(mine),
      if (tests.reminders.isNotEmpty) ...[const FinancesDevSection(), ...got(tests, isTest: true)],
    ];
  }

  Widget _document(FinanceInvoice i, {bool isTest = false, bool dated = false}) => FinanceDocumentEntry(
    key: ValueKey((i.networkId, i.id)),
    invoice: i,
    now: nowOf(i.networkId),
    acts: acts,
    roomy: roomy,
    isTest: isTest,
    dated: dated,
  );

  Widget _reminder(BuildContext context, FinanceReminder r, {required bool isTest}) {
    final l10n = context.l10n, day = financeDayOf(personalFormatOf(context), r.sentAt);
    // A reminder opens its invoice in the reminder's own workspace: an equal local invoice id on another host is another
    // invoice.
    final target = r.target ??
        [
          for (final i in [...mine.invoices, ...tests.invoices])
            if (i.networkId == r.networkId && i.id == r.invoiceId) i.target,
        ].lastOrNull;
    return KeyedSubtree(
      key: ValueKey((r.networkId ?? r.workspaceName, r.id)),
      child: KeyedSubtree(
        key: ValueKey('finances-reminder-${r.id}'),
        child: MeEntry(
          key: ValueKey('finances-reminder-open-${r.id}'),
          title: '${l10n.financesReminderLevel(r.level)} · ${r.invoiceNumber}',
          hue: financeHueOf(context, r.networkId ?? r.workspaceName, isTest: isTest),
          from: day.from,
          to: day.to,
          lines: [
            if (isTest) DevLabel(name: r.workspaceName, small: true) else Text(r.workspaceName),
            if (r.automatic) Text(l10n.financesAutomatic),
          ],
          onTap: target == null ? null : () => openReminder(r, target),
        ),
      ),
    );
  }
}

/// My payments, from my personal home and from the connected hosts, each once by workspace and id; a host offers its next
/// page after them.
class FinancesPayments extends ConsumerWidget {
  const FinancesPayments({
    super.key,
    required this.filter,
    required this.hostPayments,
    required this.zones,
    required this.devIds,
    required this.roomy,
  });

  /// The business and the period they are narrowed to (#2557 C4).
  final FinanceFilter filter;

  /// C6 — my payments on the connected hosts, as they answer.
  final List<AccountActivity> hostPayments;

  /// The business zone of each workspace, so a payment's year is read on its business's calendar.
  final Map<String, String?> zones;

  /// My development spaces: their payments wear the colour of test data and are labelled DEV.
  final Set<String> devIds;
  final bool roomy;

  bool _kept(AccountActivity e) =>
      (filter.workspaceId == null || e.networkId == filter.workspaceId) &&
      filter.inPeriod(e.occurredAt, timezone: zones[e.networkId]);

  /// Reads the personal home's payments again, beside the overview's.
  static Future<void> refresh(WidgetRef ref) {
    ref.invalidate(accountActivityProvider(AccountActivityKind.payments));
    return ref.read(accountActivityProvider(AccountActivityKind.payments).future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final home = ref.watch(accountActivityProvider(AccountActivityKind.payments));
    Widget list(Iterable<AccountActivity> all) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _byMonth(context, all.where(_kept), at: (e) => e.occurredAt, entry: (e) => _payment(context, ref, e)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HostPaymentPages(
          builder: (more) {
            final away = [...hostPayments, ...more];
            return switch (home) {
              AsyncData(value: final own) => switch (FinanceOverview.newestFirst(
                FinanceOverview(payments: own).merge(FinanceOverview(payments: away)).payments,
              )) {
                final all when all.any(_kept) => list(all),
                _ => _nothing(
                  context,
                  'finances-payments-empty',
                  Icons.payments_outlined,
                  l10n.accountActivityEmpty,
                  partial: false,
                ),
              },
              // The home did not answer: its Try again, and the connected hosts' payments stay.
              AsyncError(:final error) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ReadFailureBanner(
                    error: error,
                    retryKey: const ValueKey('finances-payments-retry'),
                    onRetry: () => ref.invalidate(accountActivityProvider(AccountActivityKind.payments)),
                  ),
                  list(FinanceOverview.newestFirst(away)),
                ],
              ),
              _ => const LoadingView(),
            };
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.all(MeSpace.s2),
            child: TextButton.icon(
              key: const ValueKey('finances-full-history'),
              icon: const Icon(Icons.history_rounded),
              label: Text(l10n.financesFullHistory),
              onPressed: () => accountActivityPage.open<void>(context, null),
            ),
          ),
        ),
      ],
    );
  }

  Widget _payment(BuildContext context, WidgetRef ref, AccountActivity e) {
    final isTest = devIds.contains(e.networkId), day = financeDayOf(personalFormatOf(context), e.occurredAt);
    return KeyedSubtree(
      key: ValueKey((e.networkId, e.id)),
      child: KeyedSubtree(
        key: ValueKey('finances-payment-${e.id}'),
        child: MeEntry(
          key: ValueKey('finances-payment-open-${e.id}'),
          title: e.description.isEmpty ? context.l10n.eventTypePayment : paymentDescription(context.l10n, e),
          hue: financeHueOf(context, e.networkId, isTest: isTest),
          from: day.from,
          to: day.to,
          corner: switch (e.amountCents) {
            null => null,
            final cents => FinanceAmount(cents, currency: e.currency, id: e.id, hides: !roomy),
          },
          lines: [if (isTest) DevLabel(name: e.workspaceName, small: true) else Text(e.workspaceName)],
          onTap: () => openMyPayment(context, ref, e.target, e.occurredAt, e.workspaceName),
        ),
      ),
    );
  }
}
