// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #934 — the guided repartition: a shared cost proposed over the
// members by subscription share, each member excludable and — under the
// custom method — weighted, then booked through the same
// distribute_expense as the one-expense sheet (#828), and the adjusted
// rule remembered so next month proposes it again.
// #4795 -- a long task (LongTaskPage): the cost, the rule and the members in
// one form, the shares beside it at the desk (after the fields below), and Book
// as the form's confirm button.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/outcome_or_throw.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/book_repartition.dart';
import '../../domain/workspace_status.dart';
import '../../providers/money_providers.dart';

class RepartitionWizardScreen extends ConsumerStatefulWidget {
  const RepartitionWizardScreen({super.key});
  @override
  ConsumerState<RepartitionWizardScreen> createState() => _State();
}

class _State extends ConsumerState<RepartitionWizardScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late String _period;
  RepartitionRule? _rule;
  bool _remember = true;
  final _weights = <String, TextEditingController>{};

  /// #5148 — set once the cost is booked: nothing is left to lose.
  bool _booked = false;

  /// #5148 — a cost typed or a rule changed and not booked yet: leaving asks.
  bool get _dirty =>
      !_booked && (_title.text.trim().isNotEmpty || _amount.text.trim().isNotEmpty || _rule != null);

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider).now();
    _period = yearMonth(now.year, now.month);
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _cents {
    // #1140 — the currency's own minor digits, never a literal 100.
    final c = appFormatOf(context).parseMinor(_amount.text);
    return (c == null || c == 0) ? null : c;
  }

  RepartitionRule _effectiveRule() =>
      _rule ?? ref.read(repartitionRuleProvider).settled ?? const RepartitionRule(); // empty-ok: the steps that use the rule wait for it (build)

  List<RepartitionMember> _pool() {
    final rule = _effectiveRule();
    // Read only once the members answered (the steps wait for them).
    final members = ref.read(workspaceMembersProvider).settled ?? const []; // empty-ok: the steps that split wait for the members (build)
    final names = ref.read(memberNamesProvider).settled ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
    return [
      for (final m in members)
        if (m.status == MemberStatus.active && !m.isKiosk && !rule.excluded.contains(m.id))
          (
            id: m.id,
            name: names[m.id] ?? '',
            subscriptionPct: m.subscriptionPct,
            usageDays: 0,
            customWeight: rule.weights[m.id] ?? m.subscriptionPct,
          ),
    ];
  }

  List<RepartitionShare> _shares() {
    final cents = _cents;
    if (cents == null) return const [];
    return distributeExpense(
      amountCents: cents,
      members: _pool(),
      method: _effectiveRule().method,
    );
  }

  /// The fields left to fill before Book, by their key.
  FieldErrors _errors(AppLocalizations l10n) => {
    if (_title.text.trim().isEmpty) 'title': l10n.fieldProblemRequired,
    if (_cents == null) 'amount': l10n.amountFieldRequired,
  };

  /// Books the shares: null once booked (the page closes), else what
  /// stopped it, said above the form's buttons.
  Future<String?> _book() async {
    final l10n = context.l10n;
    final failed = l10n.workspaceGenericError;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final cents = _cents;
    final shares = _shares();
    if (workspace == null || cents == null) return failed;
    if (shares.isEmpty) return l10n.repartitionNoShares;
    final rule = _effectiveRule();
    var notBooked = false;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'repartition wizard failed',
      errorText: failed,
      action: () async {
        // The order is the decision, so it lives in the command
        // (#1532): the rule first, the money second.
        final outcome = await ref.read(repartitionsProvider).book(
          workspaceId: workspace.id,
          title: _title.text.trim(),
          amountCents: cents,
          period: _period,
          rule: rule,
          shares: shares,
          remember: _remember,
        );
        notBooked = isRepartitionNotBooked(outcome);
        // A failed distribution is said by the guarded path.
        if (!notBooked) valueOrThrow(outcome);
      },
    );
    if (!mounted) return null;
    if (!ok) return failed;
    // `RepartitionNotBooked` is a refusal, not a crash: the rule could
    // not be saved and NOTHING was distributed, so the page stays open
    // on the same amounts and Book can simply be pressed again.
    if (notBooked) return l10n.repartitionRuleNotSaved;
    // #5148 -- booked: nothing is left to lose, so the leave question is down before the page closes.
    setState(() => _booked = true);
    ref.invalidate(repartitionRuleProvider);
    AppSnack.success(context, l10n.repartitionBooked);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // Watched, not merely read: `_pool()` reads these two, and a `read`
    // on an auto-disposed async provider that nothing is subscribed to
    // answers `loading` — an empty member pool, so an empty share list,
    // so a Book button that is offered and does nothing (#1532).
    // #3680 — the split is computed only over a member list that was read,
    // #3742 — and over the business's own split rule, read: the form waits
    // for both, or says they failed.
    final membersRead = ref.watch(workspaceMembersProvider);
    ref.watch(memberNamesProvider);
    final ruleRead = ref.watch(repartitionRuleProvider);
    final standIn = ReadsAnswer.settled([membersRead, ruleRead]).standIn(
      onRetry: () => ref
        ..invalidate(workspaceMembersProvider)
        ..invalidate(repartitionRuleProvider),
    );
    final currency = appFormatOf(context).moneyIn(workspace?.currencyCode);
    final rule = _effectiveRule();
    final shares = _shares();
    final total = shares.fold<int>(0, (s, x) => s + x.amountCents);
    final summary = standIn != null
        ? null
        : _summary(l10n, theme, rule: rule, shares: shares, currency: currency, total: total);
    // #5148 -- any way out asks while a cost is typed and not booked (the route's onExit asks the same guard).
    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      child: LongTaskPage(
        title: l10n.repartitionWizardTitle,
        fallbackAddress: Routes.money,
        summary: summary,
        form: standIn ??
            AppFormSheet(
              title: l10n.repartitionWizardTitle,
              submitLabel: l10n.repartitionSubmit,
              submitKey: const ValueKey('wizard-book'),
              summary: summary,
              validate: () => _errors(l10n),
              onSubmit: _book,
              builder: (context, _) => [
                ..._costFields(l10n, theme),
                _ruleStep(l10n, theme, rule: rule, shares: shares, currency: currency),
                AppSwitchRow(
                  key: const ValueKey('wizard-remember'),
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                  title: l10n.repartitionRememberRule,
                ),
              ],
            ),
      ),
    );
  }

  /// The cost: what it is, how much, and the month it lands on.
  List<Widget> _costFields(AppLocalizations l10n, ThemeData theme) => [
    AppTextField(
      key: const ValueKey('wizard-title'),
      fieldKey: 'title',
      controller: _title,
      label: l10n.repartitionTitleLabel,
      onChanged: (_) => setState(() {}),
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('wizard-amount'),
      fieldKey: 'amount',
      controller: _amount,
      label: l10n.repartitionAmountLabel,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
    ),
    Row(
      children: [
        IconButton(
          tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
          key: const ValueKey('wizard-period-prev'),
          icon: const Icon(Icons.chevron_left),
          onPressed: () => setState(() => _period = _shift(_period, -1)),
        ),
        Expanded(child: Center(child: Text(_period, style: theme.textTheme.titleMedium))),
        IconButton(
          tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
          key: const ValueKey('wizard-period-next'),
          icon: const Icon(Icons.chevron_right),
          onPressed: () => setState(() => _period = _shift(_period, 1)),
        ),
      ],
    ),
  ];

  Widget _ruleStep(
    AppLocalizations l10n,
    ThemeData theme, {
    required RepartitionRule rule,
    required List<RepartitionShare> shares,
    required MoneyFormat currency,
  }) {
    return FormSection(
      title: l10n.repartitionStepRule,
      children: [
        Text(l10n.repartitionRuleHint),
        AppCompactDropdown<RepartitionMethod>(
          key: const ValueKey('wizard-method'),
          expanded: true,
          semanticLabel: l10n.repartitionRuleHint,
          value: rule.method,
          items: [
            for (final m in const [RepartitionMethod.subscription, RepartitionMethod.equal, RepartitionMethod.custom])
              (m, m.name),
          ],
          onChanged: (m) => setState(() => _rule = rule.copyWith(method: m)),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in ref.watch(workspaceMembersProvider).requireValue.where((m) => m.status == MemberStatus.active && !m.isKiosk))
              _memberTile(l10n, theme, m, rule: rule, shares: shares, currency: currency),
          ],
        ),
      ],
    );
  }

  /// One active member: included or not, weighted under the custom
  /// method, and the share the current rule gives them.
  Widget _memberTile(
    AppLocalizations l10n,
    ThemeData theme,
    Member m, {
    required RepartitionRule rule,
    required List<RepartitionShare> shares,
    required MoneyFormat currency,
  }) {
    final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
    final share = shares.where((s) => s.memberId == m.id).firstOrNull;
    final excluded = rule.excluded.contains(m.id);
    final pctLabel = appFormatOf(context).ratePercent(m.subscriptionPct);
    final weight = _weights.putIfAbsent(
      m.id,
      () => TextEditingController(text: (rule.weights[m.id] ?? m.subscriptionPct).toString()),
    );
    return CheckboxListTile(
      key: ValueKey('wizard-member-${m.id}'),
      contentPadding: EdgeInsets.zero,
      value: !excluded,
      onChanged: (on) => setState(() {
        final ex = {...rule.excluded};
        if (on ?? false) {
          ex.remove(m.id);
        } else {
          ex.add(m.id);
        }
        _rule = rule.copyWith(excluded: ex);
      }),
      title: Text(names[m.id] ?? ''),
      subtitle: Row(
        children: [
          Text(pctLabel),
          if (rule.method == RepartitionMethod.custom) ...[
            const SizedBox(width: AppSpacing.md),
            SizedBox(
              width: 72,
              child: AppTextField(
                key: ValueKey('wizard-weight-${m.id}'),
                controller: weight,
                label: l10n.repartitionWizardWeight,
                keyboardType: TextInputType.number,
                onChanged: (v) => setState(() => _rule = rule.copyWith(
                    weights: {...rule.weights, m.id: parseDecimalInput(v, grouping: false) ?? 0})),
                dense: true,
              ),
            ),
          ],
        ],
      ),
      secondary: Text(
        share == null ? '—' : currency.formatMinor(share.amountCents),
        key: ValueKey('wizard-share-${m.id}'),
        style: theme.textTheme.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }

  /// What the form comes to: the cost, each member's share and their total.
  Widget _summary(
    AppLocalizations l10n,
    ThemeData theme, {
    required RepartitionRule rule,
    required List<RepartitionShare> shares,
    required MoneyFormat currency,
    required int total,
  }) {
    final cents = _cents;
    return Column(
      key: const ValueKey('wizard-summary'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.repartitionPreview, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        Text(_title.text.trim(), style: theme.textTheme.titleMedium),
        Text('${currency.formatMinor(cents ?? 0)} · $_period · ${rule.method.name}'),
        if (cents != null && shares.isEmpty)
          Text(
            l10n.repartitionNoShares,
            key: const ValueKey('wizard-no-shares'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        for (final s in shares)
          ListTile(
            key: ValueKey('wizard-summary-share-${s.memberId}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(s.memberName),
            trailing: Text(currency.formatMinor(s.amountCents)),
          ),
        const Divider(),
        ListTile(
          key: const ValueKey('wizard-shares-total'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.repartitionSharesTotal),
          trailing: Text(currency.formatMinor(total)),
        ),
      ],
    );
  }

  static String _shift(String ym, int months) {
    final y = int.parse(ym.substring(0, 4));
    final m = int.parse(ym.substring(5, 7));
    final d = DateTime(y, m + months);
    return yearMonth(d.year, d.month);
  }
}
