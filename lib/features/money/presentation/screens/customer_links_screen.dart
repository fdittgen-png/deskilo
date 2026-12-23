// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the business asked (`/settings/customer-links`): the link codes its
// admin makes for suppliers (#4565), the links other businesses asked of it, and
// its admin's answer. It reads who asks and for
// which customer, the state and the dates, nothing else of the seller. A list
// that could not be read says so: it is never shown as "nobody asked".
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_in_section.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../widgets/asked_party_links.dart';
import '../widgets/billing_party_link_texts.dart';
import 'money_view_data.dart';

class CustomerLinksScreen extends ConsumerStatefulWidget {
  const CustomerLinksScreen({super.key});

  @override
  ConsumerState<CustomerLinksScreen> createState() =>
      _CustomerLinksScreenState();
}

class _CustomerLinksScreenState extends ConsumerState<CustomerLinksScreen> {
  bool _busy = false;

  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<void>> Function() action,
  ) async {
    setState(() => _busy = true);
    final outcome = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = context.l10n;
    switch (billingPartyLinkProblemText(l10n, outcome)) {
      case final problem?:
        AppSnack.error(context, problem);
      case null:
        AppSnack.success(context, l10n.businessLinkSaved);
    }
    ref.invalidate(askedBillingPartyLinksProvider(workspaceId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    // #4795 slice 3 -- a Records page: "Make a code" worded in the bar, the codes and the requests as tables in
    // sections, the teachers' and suppliers' links below them
    return MasterListPage(
      title: l10n.businessLinksAskedTitle,
      create: ListNew(
        key: const ValueKey('customer-link-code-make'),
        label: l10n.businessLinkCodeMake,
        onPressed: workspace == null || _busy ? null : () => _makeCode(workspace.id),
      ),
      actions: [HelpDot(l10n.businessLinksAskedTitle, anchor: MoneyHelpAnchor.moneyBillingLink)],
      table: workspace == null ? const SizedBox.shrink() : _body(context, workspace.id),
    );
  }

  Future<void> _makeCode(String workspaceId) async {
    setState(() => _busy = true);
    final outcome = await ref
        .read(billingPartyLinkCommandProvider)
        .makeCode(workspaceId, newRequestId());
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(billingPartyLinkCodesProvider(workspaceId));
    final l10n = context.l10n;
    switch (outcome) {
      case CommandDone(value: (code: final code, text: final text?)):
        await _showCode(text, code);
      case _:
        AppSnack.error(
          context,
          billingPartyLinkProblemText(l10n, outcome) ?? l10n.businessLinkFailed,
        );
    }
  }

  Future<void> _showCode(String text, BillingPartyLinkCode code) {
    final l10n = context.l10n;
    final until = personalFormatOf(context).dates(DateShape.date).format(code.expiresAt);
    return showAppDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: const ValueKey('customer-link-code-made'),
        scrollable: true,
        title: Text(l10n.businessLinkCodeMadeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.businessLinkCodeMadeBody(until)),
            const SizedBox(height: AppSpacing.md),
            SelectableText(
              text,
              key: const ValueKey('customer-link-code-value'),
              style: Theme.of(dialog).textTheme.headlineSmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('customer-link-code-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (dialog.mounted) AppSnack.success(dialog, l10n.businessLinkCodeCopied);
            },
            child: Text(l10n.businessLinkCodeCopy),
          ),
          FilledButton(
            key: const ValueKey('customer-link-code-close'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  Widget _codes(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final codes = ref.watch(billingPartyLinkCodesProvider(workspaceId));
    final date = personalFormatOf(context).dates(DateShape.date).format;
    final now = ref.watch(clockProvider).now();
    String state(BillingPartyLinkCode code) => switch (code.stateAt(now)) {
      BillingPartyLinkCodeState.open => l10n.businessLinkCodeOpen(date(code.expiresAt)),
      BillingPartyLinkCodeState.used => l10n.businessLinkCodeUsed,
      BillingPartyLinkCodeState.revoked => l10n.businessLinkCodeRevoked,
      BillingPartyLinkCodeState.expired => l10n.businessLinkCodeExpired,
    };
    List<RecordAction<BillingPartyLinkCode>> actions(BillingPartyLinkCode code) => [
      if (code.stateAt(now) == BillingPartyLinkCodeState.open)
        RecordAction(
          id: 'revoke',
          label: l10n.badgeRevoke,
          icon: Icons.block_outlined,
          onRun: (code) async {
            await _run(workspaceId, () => ref.read(billingPartyLinkCommandProvider).revokeCode(code.id));
            ref.invalidate(billingPartyLinkCodesProvider(workspaceId));
          },
        ),
    ];
    return _Section(
      title: l10n.businessLinkCodesTitle,
      child: AsyncReadBody.part(
        value: codes,
        retryKey: const ValueKey('customer-link-codes-retry'),
        onRetry: () => ref.invalidate(billingPartyLinkCodesProvider(workspaceId)),
        refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
        // none made: the sentence alone, never an empty table's height
        data: (all) => all.isEmpty
            ? Text(l10n.businessLinkCodesEmpty, key: const ValueKey('customer-link-codes-empty'))
            : RecordsInSection(
          // a card on a phone holds two lines and its buttons: one row's room more
          rows: all.length + 1,
          table: RecordsTable<BillingPartyLinkCode>(
            tableId: 'customer-link-codes',
            rows: all,
            keyOf: (c) => c.id,
            nameOf: (c) => l10n.businessLinkCodeMadeOn(date(c.createdAt)),
            searchText: state,
            onOpen: (_) {},
            empty: Center(child: Text(l10n.businessLinkCodesEmpty, key: const ValueKey('customer-link-codes-empty'))),
            columns: [
              RecordColumn(
                id: 'made',
                label: l10n.customerLinksColumnCode,
                flex: 2,
                hideable: false,
                sortKey: (c) => c.createdAt,
                cell: (_, c) => Text(l10n.businessLinkCodeMadeOn(date(c.createdAt))),
              ),
              RecordColumn(id: 'state', label: l10n.masterListState, flex: 3, cell: (_, c) => Text(state(c))),
            ],
            rowActions: actions,
            cardBuilder: (context, c) => RecordCard<BillingPartyLinkCode>(
              key: ValueKey('customer-link-code-${c.id}'),
              row: c,
              title: l10n.businessLinkCodeMadeOn(date(c.createdAt)),
              subtitle: state(c),
              actions: actions(c),
              keyOf: (a) => ValueKey('customer-link-code-${a.id}-${c.id}'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final asked = ref.watch(askedBillingPartyLinksProvider(workspaceId));
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _codes(context, workspaceId),
          const Divider(),
          _Section(
            title: l10n.businessLinksAskedTitle,
            intro: l10n.businessLinksAskedIntro,
            child: AsyncReadBody.part(
              value: asked,
              refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
              retryKey: const ValueKey('customer-links-retry'),
              onRetry: () => ref.invalidate(askedBillingPartyLinksProvider(workspaceId)),
              data: (all) => all.isEmpty
                  ? Text(l10n.businessLinksAskedEmpty, key: const ValueKey('customer-links-empty'))
                  // a card on a phone holds the request, its state and its buttons: one row's room more
                  : RecordsInSection(rows: all.length + 1, table: _asked(context, workspaceId, all)),
            ),
          ),
          const Divider(),
          AskedPartyLinks(workspaceId: workspaceId), // #4690 the teachers' and suppliers' links
        ],
      ),
    );
  }

  /// The requests other businesses made of this one: who asks for which customer, its state and day; confirm or
  /// refuse a request, end a confirmed link.
  Widget _asked(BuildContext context, String workspaceId, List<AskedBillingPartyLink> all) {
    final l10n = context.l10n;
    final commands = ref.read(billingPartyLinkCommandProvider);
    final date = personalFormatOf(context).dates(DateShape.date).format;
    String line(AskedBillingPartyLink link) => l10n.businessLinkAskedLine(link.seller, link.customer);
    void decide(AskedBillingPartyLink link, {required bool accept}) =>
        _run(workspaceId, () => commands.decide(link.id, accept: accept));
    List<RecordAction<AskedBillingPartyLink>> actions(AskedBillingPartyLink link) => [
      if (link.state == BillingPartyLinkState.requested) ...[
        RecordAction(
          id: 'confirm',
          label: l10n.businessLinkConfirm,
          icon: Icons.check_circle_outline,
          onRun: (link) => decide(link, accept: true),
        ),
        RecordAction(
          id: 'refuse',
          label: l10n.businessLinkRefuse,
          icon: Icons.cancel_outlined,
          onRun: (link) => decide(link, accept: false),
        ),
      ],
      if (link.state == BillingPartyLinkState.confirmed)
        RecordAction(
          id: 'end',
          label: l10n.businessLinkEnd,
          icon: Icons.link_off_outlined,
          onRun: (link) => _run(workspaceId, () => commands.revoke(link.id)),
        ),
    ];
    return RecordsTable<AskedBillingPartyLink>(
      tableId: 'customer-links',
      rows: all,
      keyOf: (link) => link.id,
      nameOf: line,
      searchText: line,
      onOpen: (_) {},
      empty: Center(child: Text(l10n.businessLinksAskedEmpty, key: const ValueKey('customer-links-empty'))),
      columns: [
        RecordColumn(id: 'request', label: l10n.customerLinksColumnRequest, flex: 4, hideable: false, cell: (_, link) => Text(line(link))),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          flex: 2,
          cell: (_, link) => Text(billingPartyLinkStateText(l10n, link.state)),
        ),
        RecordColumn(
          id: 'asked',
          label: l10n.customerLinksColumnAsked,
          flex: 2,
          staysBeside: false,
          sortKey: (link) => link.requestedAt,
          cell: (_, link) => Text(date(link.requestedAt)),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, link) => RecordCard<AskedBillingPartyLink>(
        key: ValueKey('customer-link-${link.id}'),
        row: link,
        title: line(link),
        subtitle: '${billingPartyLinkStateText(l10n, link.state)} · ${l10n.businessLinkAskedOn(date(link.requestedAt))}',
        actions: actions(link),
        keyOf: (a) => ValueKey('customer-link-${a.id}-${link.id}'),
      ),
    );
  }
}

/// A part of the page: its name, what it is for, and its table.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.intro});

  final String title;
  final String? intro;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      if (intro case final words?) Text(words),
      const SizedBox(height: AppSpacing.sm),
      child,
    ],
  );
}
