// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #934 — the guided repartition: a shared cost proposed over the
// members by subscription share, each member excludable and — under the
// custom method — weighted, then booked through the same
// distribute_expense as the one-expense sheet (#828), and the adjusted
// rule remembered so next month proposes it again.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/outcome_or_throw.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/book_repartition.dart';
import '../../domain/workspace_status.dart';
import '../../providers/money_providers.dart';
import '../widgets/wizard_scaffold.dart';

class RepartitionWizardScreen extends ConsumerStatefulWidget {
  const RepartitionWizardScreen({super.key});
  @override
  ConsumerState<RepartitionWizardScreen> createState() => _State();
}

class _State extends ConsumerState<RepartitionWizardScreen> {
  int _step = 0;
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late String _period;
  RepartitionRule? _rule;
  bool _remember = true;
  bool _busy = false;
  final _weights = <String, TextEditingController>{};

  /// #5148 — set once the cost is booked: nothing is left to lose.
  bool _booked = false;

  /// #5148 — a cost typed or a rule changed and not booked yet: leaving asks.
  bool get _dirty =>
      !_booked && (_title.text.trim().isNotEmpty || _amount.text.trim().isNotEmpty || _rule != null || _step > 0);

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
      _rule ?? ref.read(repartitionRuleProvider).value ?? const RepartitionRule(); // empty-ok: the steps that use the rule wait for it (build)

  List<RepartitionMember> _pool() {
    final rule = _effectiveRule();
    // Read only once the members answered (the steps wait for them).
    final members = ref.read(workspaceMembersProvider).value ?? const []; // empty-ok: the steps that split wait for the members (build)
    final names = ref.read(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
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

  Future<void> _book() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final cents = _cents;
    final shares = _shares();
    if (workspace == null || cents == null || shares.isEmpty) return;
    setState(() => _busy = true);
    final rule = _effectiveRule();
    var notBooked = false;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'repartition wizard failed',
      errorText: l10n.workspaceGenericError,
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
    if (!mounted) return;
    // #5148 -- booked: nothing is left to lose, so the leave question is down before the wizard closes.
    setState(() {
      _busy = false;
      _booked = ok && !notBooked;
    });
    // `RepartitionNotBooked` is a refusal, not a crash: the rule could
    // not be saved and NOTHING was distributed, so the sheet stays open
    // on the same amounts and Book can simply be pressed again.
    if (ok && notBooked) {
      AppSnack.error(
          context,
          l10n.repartitionRuleNotSaved);
      return;
    }
    if (ok) {
      ref.invalidate(repartitionRuleProvider);
      AppSnack.success(context, l10n.repartitionBooked);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(Navigator.of(context).maybePop());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final steps = <WizardStepSpec>[
      (name: 'cost', label: l10n.repartitionStepCost),
      (name: 'rule', label: l10n.repartitionStepRule),
      (name: 'book', label: l10n.repartitionStepBook),
    ];
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // Watched, not merely read: `_pool()` reads these two, and a `read`
    // on an auto-disposed async provider that nothing is subscribed to
    // answers `loading` — an empty member pool, so an empty share list,
    // so a Book button that is offered and does nothing (#1532).
    // #3680 — the split is computed only over a member list that was read:
    // the rule and booking steps wait for it, or say it failed.
    final membersRead = ref.watch(workspaceMembersProvider);
    ref.watch(memberNamesProvider);
    // #3742 — and over the business's own split rule, read.
    final ruleRead = ref.watch(repartitionRuleProvider);
    final membersStandIn = ReadsAnswer.of([membersRead, ruleRead]).standIn(
      onRetry: () => ref
        ..invalidate(workspaceMembersProvider)
        ..invalidate(repartitionRuleProvider),
    );
    final currency = appFormatOf(context).moneyIn(workspace?.currencyCode);
    final rule = _effectiveRule();
    final shares = _shares();
    final total = shares.fold<int>(0, (s, x) => s + x.amountCents);
    final costComplete = _title.text.trim().isNotEmpty && _cents != null;

    final summary = '${currency.formatMinor(_cents ?? 0)} · $_period · ${rule.method.name}';
    final Widget body = switch (_step) {
      0 => _costStep(l10n, theme),
      _ when membersStandIn != null => membersStandIn,
      1 => _ruleStep(l10n, theme, rule: rule, shares: shares, currency: currency, total: total),
      _ => _bookStep(l10n, theme, summary: summary, shares: shares, currency: currency),
    };
    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      child: WizardScaffold(
      title: l10n.repartitionWizardTitle,
      steps: steps,
      index: _step,
      body: body,
      onBack: _step == 0 ? null : () => setState(() => _step--),
      onNext: _step >= 2 ? null : () => setState(() => _step++),
      nextEnabled: _step == 0 ? costComplete : shares.isNotEmpty,
      onFinish: _step == 2 && !_busy && shares.isNotEmpty ? _book : null,
      finishKey: const ValueKey('wizard-book'),
      finishEnabled: !_busy && shares.isNotEmpty,
      ),
    );
  }

  Widget _costStep(AppLocalizations l10n, ThemeData theme) {
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        AppTextField(
          key: const ValueKey('wizard-title'),
          controller: _title,
          label: l10n.repartitionTitleLabel,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('wizard-amount'),
          controller: _amount,
          label: l10n.repartitionAmountLabel,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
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
      ],
    );
  }

  Widget _ruleStep(
    AppLocalizations l10n,
    ThemeData theme, {
    required RepartitionRule rule,
    required List<RepartitionShare> shares,
    required MoneyFormat currency,
    required int total,
  }) {
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        Text(l10n.repartitionRuleHint),
        const SizedBox(height: AppSpacing.md),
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
        const SizedBox(height: AppSpacing.md),
        for (final m in ref.watch(workspaceMembersProvider).requireValue.where((m) => m.status == MemberStatus.active && !m.isKiosk))
          Builder(builder: (context) => _memberTile(l10n, theme, m, rule: rule, shares: shares, currency: currency)),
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

  Widget _bookStep(
    AppLocalizations l10n,
    ThemeData theme, {
    required String summary,
    required List<RepartitionShare> shares,
    required MoneyFormat currency,
  }) {
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        Text(_title.text.trim(), style: theme.textTheme.titleMedium),
        Text(summary),
        const SizedBox(height: AppSpacing.md),
        for (final s in shares)
          ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(s.memberName), trailing: Text(currency.formatMinor(s.amountCents))),
        const Divider(),
        SwitchListTile(
          key: const ValueKey('wizard-remember'),
          contentPadding: EdgeInsets.zero,
          value: _remember,
          onChanged: (v) => setState(() => _remember = v),
          title: Text(l10n.repartitionRememberRule),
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
