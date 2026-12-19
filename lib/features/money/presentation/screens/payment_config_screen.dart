// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/payment_provider.dart';
import '../../domain/settlement_fetch.dart';
import '../../providers/money_providers.dart';
import '../../providers/settlement_review_providers.dart';
import '../payment_provider_labels.dart';
import '../widgets/settlement_review_list.dart';

/// Owner-only online-payment configuration (migration 0047): enter each
/// provider's server credentials from the app instead of the CLI. Secrets
/// go to the deny-all `payment_credentials` table via an owner-gated RPC
/// and are never read back — a set secret shows as "•••• set" and blank
/// means "keep". Each community configures its OWN provider account.
class PaymentConfigScreen extends ConsumerStatefulWidget {
  const PaymentConfigScreen({super.key});

  @override
  ConsumerState<PaymentConfigScreen> createState() =>
      _PaymentConfigScreenState();
}

class _PaymentConfigScreenState extends ConsumerState<PaymentConfigScreen> {
  Map<PaymentProvider, PaymentProviderStatus>? _status;

  /// #5148 — the provider cards holding a change not yet saved; Back asks while there is one.
  final _unsaved = ValueNotifier<Set<PaymentProvider>>(const {});

  void _markUnsaved(PaymentProvider provider, {required bool unsaved}) {
    if (_unsaved.value.contains(provider) == unsaved) return;
    _unsaved.value = unsaved ? {..._unsaved.value, provider} : ({..._unsaved.value}..remove(provider));
  }

  @override
  void dispose() {
    _unsaved.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Post-frame: _load reads AppLocalizations (via runGuarded), which
    // needs an established inherited context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    Map<PaymentProvider, PaymentProviderStatus> status = const {};
    if (!await runGuarded(
      context,
      domain: 'payments',
      message: 'payment config load failed',
      errorText: context.l10n.workspaceGenericError,
      action: () async {
        status = await ref
            .read(paymentGatewayRepositoryProvider)
            .fetchPaymentGatewayStatus(workspace.id);
      },
    )) {
      return;
    }
    if (mounted) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = _status;
    return UnsavedChangesGuard(
      isDirty: () => _unsaved.value.isNotEmpty,
      refreshOn: _unsaved,
      child: Scaffold(
      appBar: pageBar(context,
        title: l10n.payConfigTitle,
      ),
      body: status == null
          ? const LoadingView()
          : ListView(
              padding: AppSpacing.gutterAll,
              children: [
                Text(
                  l10n.payConfigIntro,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final provider in PaymentProvider.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: _ProviderCard(
                      key: ValueKey('pay-config-${provider.wireName}'),
                      provider: provider,
                      status: status[provider] ??
                          const PaymentProviderStatus(),
                      onChanged: _load,
                      onUnsaved: (unsaved) => _markUnsaved(provider, unsaved: unsaved),
                    ),
                  ),
              ],
            ),
      ),
    );
  }
}

class _ProviderCard extends ConsumerStatefulWidget {
  const _ProviderCard({
    super.key,
    required this.provider,
    required this.status,
    required this.onChanged,
    required this.onUnsaved,
  });

  final PaymentProvider provider;
  final PaymentProviderStatus status;
  final Future<void> Function() onChanged;

  /// #5148 — whether the card holds a change not yet saved, said each time that changes.
  final ValueChanged<bool> onUnsaved;

  @override
  ConsumerState<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends ConsumerState<_ProviderCard> {
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    for (final field in paymentProviderFields[widget.provider]!) {
      // Non-secret fields are seeded with their current value (echoed by
      // the status); secret fields always start blank.
      // Non-secret fields seed with their current value; a choice field
      // (env) defaults to its first option so it always sends a value.
      final current = field.secret
          ? ''
          : widget.status.publicFields[field.key] ??
              (field.options?.first ?? '');
      _controllers[field.key] = TextEditingController(text: current)..addListener(_report);
    }
    _stored = _texts();
  }

  /// What the card held when it was read or last saved.
  late Map<String, String> _stored;

  Map<String, String> _texts() => {for (final e in _controllers.entries) e.key: e.value.text.trim()};

  void _report() {
    final now = _texts();
    widget.onUnsaved(now.entries.any((e) => _stored[e.key] != e.value));
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _fieldLabel(AppLocalizations l10n, PaymentConfigKey name) => switch (name) {
        PaymentConfigKey.clientId => l10n.payFieldClientId,
        PaymentConfigKey.secret => l10n.payFieldSecret,
        PaymentConfigKey.env => l10n.payFieldEnv,
        PaymentConfigKey.webhookId => l10n.payFieldWebhookId,
        PaymentConfigKey.returnUrl => l10n.payFieldReturnUrl,
        PaymentConfigKey.secretKey => l10n.payFieldSecretKey,
        PaymentConfigKey.webhookSecret => l10n.payFieldWebhookSecret,
        PaymentConfigKey.apiKey => l10n.payFieldApiKey,
      };

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final config = {
      for (final e in _controllers.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    };
    if (config.isEmpty) return;
    if (!await runGuarded(
      context,
      domain: 'payments',
      message: 'payment config save failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(paymentGatewayRepositoryProvider).setPaymentCredentials(
            workspace.id,
            widget.provider,
            config,
          ),
    )) {
      return;
    }
    if (!mounted) return;
    AppSnack.success(context, l10n.billingSaved);
    // Clear the secret fields again (never re-shown) and reload the status.
    for (final field in paymentProviderFields[widget.provider]!) {
      if (field.secret) _controllers[field.key]!.clear();
    }
    _stored = _texts();
    _report();
    await widget.onChanged();
  }

  /// #3504 -- reads the provider's settlements on demand and says how many
  /// payouts were recorded.
  Future<void> _fetchSettlements() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    SettlementFetch? result;
    if (!await runGuarded(
      context,
      domain: 'payments',
      message: 'payment settlements fetch failed',
      action: () async => result = await ref
          .read(paymentGatewayRepositoryProvider)
          .fetchProviderSettlements(workspace.id, widget.provider),
    )) {
      return;
    }
    if (!mounted) return;
    AppSnack.success(context, l10n.payConfigSettlementsFetched('${result?.imported ?? 0}'));
    // #3510: what the fetch refused is read with the rest of the reviews.
    ref.invalidate(settlementReviewListProvider(workspace.id));
  }

  /// #3510 -- Mollie's settlement reports kept for review are listed in its
  /// card, in the current workspace.
  String? _reviewsWorkspace() => widget.provider == PaymentProvider.mollie
      ? ref.watch(currentWorkspaceProvider).value?.id
      : null;

  Future<void> _remove() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    if (!await runGuarded(
      context,
      domain: 'payments',
      message: 'payment config clear failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(paymentGatewayRepositoryProvider)
          .clearPaymentProvider(workspace.id, widget.provider),
    )) {
      return;
    }
    if (!mounted) return;
    AppSnack.success(context, l10n.payConfigRemoved);
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    paymentProviderLabel(l10n, widget.provider),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                HelpDot(
                  l10n.helpHintMoneyPaymentsTip3Topic,
                  anchor: HelpAnchor.paymentsProvider,
                ),
                ReadOnlyChip(
                  label: widget.status.configured
                      ? (l10n.payConfigConfigured)
                      : (l10n.payConfigNotConfigured),
                  compact: true,
                  // The tinted chip must carry the container's on-color
                  // (contrast, field report — the container stays light in
                  // the dark theme).
                  look: ChipThemeData(
                    labelStyle: theme.textTheme.labelSmall?.copyWith(
                      color: widget.status.configured
                          ? theme.colorScheme.onSecondaryContainer
                          : null,
                    ),
                    backgroundColor: widget.status.configured
                        ? theme.colorScheme.secondaryContainer
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final field in paymentProviderFields[widget.provider]!)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: field.options != null
                    ? AppDropdownField<String>(
                        key: ValueKey('payment-config-dropdown-button-form-field-${field.key}'),
                        label: _fieldLabel(l10n, field.name),
                        value: _controllers[field.key]!.text.isEmpty
                            ? field.options!.first
                            : _controllers[field.key]!.text,
                        items: [for (final option in field.options!) (option, option)],
                        onChanged: (v) =>
                            _controllers[field.key]!.text = v ?? '',
                      )
                    : AppTextField(
                      key: ValueKey(
                          'pay-field-${widget.provider.wireName}-${field.key}',
                        ),
                      controller: _controllers[field.key]!,
                      label: _fieldLabel(l10n, field.name),
                      obscureText: field.secret,
                      helper: field.secret &&
                                  widget.status.secretKeysSet
                                      .contains(field.key)
                              ? (l10n.payConfigSecretSet)
                              : null,
                    ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                if (widget.status.configured)
                  TextButton(
                    key: const ValueKey('payment-config-pay-config-remove'),
                    onPressed: _remove,
                    child: Text(l10n.payConfigRemove),
                  ),
                if (widget.provider == PaymentProvider.mollie &&
                    widget.status.configured)
                  OutlinedButton(
                    key: const ValueKey('payment-fetch-settlements'),
                    onPressed: _fetchSettlements,
                    child: Text(l10n.payConfigSettlementsFetch),
                  ),
                const Spacer(),
                FilledButton(
                  key: ValueKey(
                    'pay-save-${widget.provider.wireName}',
                  ),
                  onPressed: _save,
                  child: Text(l10n.commonSave),
                ),
              ],
            ),
            if (_reviewsWorkspace() case final ws?)
              SettlementReviewList(workspaceId: ws),
          ],
        ),
      ),
    );
  }
}
