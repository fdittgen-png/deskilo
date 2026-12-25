// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/instance_responsibles.dart';
import '../../providers/instance_providers.dart';

/// #1829 — the Settings entry naming who answers for this installation.
/// Everyone sees it; the sheet it opens lets the owner delegate and a new
/// instance's creator take ownership. Hidden while the server has not said
/// (an older server, or Demo), so it never shows an empty promise.
class InstanceOwnerTile extends ConsumerWidget {
  const InstanceOwnerTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(instanceResponsiblesProvider).value;
    if (info == null || info.installationId.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final subtitle = info.claimable
        ? (l10n.instanceClaimTitle)
        : info.owners.isEmpty
        ? (l10n.instanceOwnerNone)
        : info.owners.map((o) => o.name).join(', ');
    return ListTile(
      key: const ValueKey('instance-owner-tile'),
      leading: const RowSign(Icons.verified_user_outlined),
      title: Text(l10n.instanceOwnerTitle),
      subtitle: Text(subtitle),
      // in Me a chevron leads to another page; this opens the panel
      trailing: Theme.of(context).extension<MeTokens>() == null ? const Icon(Icons.chevron_right) : null,
      onTap: () => showTask<void>(
        context,
        size: TaskSize.standard,
        builder: (_) => const InstanceOwnerSheet(),
      ),
    );
  }
}

class InstanceOwnerSheet extends ConsumerStatefulWidget {
  const InstanceOwnerSheet({super.key});

  @override
  ConsumerState<InstanceOwnerSheet> createState() => _InstanceOwnerSheetState();
}

class _InstanceOwnerSheetState extends ConsumerState<InstanceOwnerSheet> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _outcome;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  AppLocalizations get _l10n => context.l10n;

  Future<void> _run(String message, Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runGuarded(
      context,
      domain: 'instance',
      message: message,
      action: action,
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delegate() => _run('delegate instance role failed', () async {
    final outcome = await ref.read(instanceRolesProvider).delegate(_email.text);
    if (outcome == DelegationOutcome.delegated) _email.clear();
    ref.invalidate(instanceResponsiblesProvider);
    if (mounted) setState(() => _outcome = _outcomeText(outcome));
  });

  Future<void> _withdraw(InstanceResponsible who) async {
    final id = who.userId;
    if (id == null) return;
    final l10n = _l10n;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.instanceDelegateWithdrawTitle,
        ),
        content: Text(
          '${who.name} · ${who.email}\n'
          '${l10n.instanceDelegateWithdrawBody}',
        ),
        actions: [
          TextButton(
            key: const ValueKey('instance-owner-tile-text-button'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('instance-withdraw-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.instanceDelegateWithdrawConfirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run('withdraw instance delegation failed', () async {
      await ref.read(instanceRolesProvider).withdraw(id);
      ref.invalidate(instanceResponsiblesProvider);
      if (mounted) {
        setState(
          () => _outcome =
              _l10n.instanceDelegationWithdrawn,
        );
      }
    });
  }

  Future<void> _claim() => _run('claim instance ownership failed', () async {
    final claimed = await ref.read(instanceRolesProvider).claim();
    ref.invalidate(instanceResponsiblesProvider);
    if (!mounted) return;
    setState(
      () => _outcome = claimed
          ? (_l10n.instanceClaimDone)
          : (_l10n.instanceClaimFailed),
    );
  });

  String _outcomeText(DelegationOutcome outcome) {
    final l10n = _l10n;
    return switch (outcome) {
      DelegationOutcome.delegated => l10n.instanceDelegated,
      DelegationOutcome.unchanged =>
        l10n.instanceDelegateUnchanged,
      DelegationOutcome.noAccount =>
        l10n.instanceDelegateNoAccount,
      DelegationOutcome.unconfirmed =>
        l10n.instanceDelegateUnconfirmed,
      DelegationOutcome.alreadyOwner =>
        l10n.instanceDelegateAlreadyOwner,
      DelegationOutcome.unavailable =>
        l10n.instanceDelegateUnavailable,
    };
  }

  Future<void> _copy(String email) async {
    await Clipboard.setData(ClipboardData(text: email));
    if (!mounted) return;
    AppSnack.success(
      context,
      _l10n.instanceOwnerCopied,
    );
  }

  Widget _person(
    InstanceResponsible who, {
    Widget? action,
    required String keyId,
  }) {
    final l10n = _l10n;
    return ListTile(
      key: ValueKey('instance-person-$keyId'),
      contentPadding: EdgeInsets.zero,
      leading: const RowSign(Icons.person_outline),
      title: Text(who.name),
      subtitle: Text(who.email),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('instance-copy-$keyId'),
            tooltip: l10n.instanceOwnerCopyEmail,
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => _copy(who.email),
          ),
          ?action,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final theme = Theme.of(context);
    final info =
        ref.watch(instanceResponsiblesProvider).value ??
        InstanceResponsibles.unavailable;
    return SafeArea(
      child: Padding(
        key: const ValueKey('instance-owner-sheet'),
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.instanceOwnerTitle,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.instanceOwnerHelp,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (info.owners.isEmpty)
                Text(
                  l10n.instanceOwnerNone,
                  key: const ValueKey('instance-owner-none'),
                ),
              for (var i = 0; i < info.owners.length; i++)
                _person(info.owners[i], keyId: 'owner-$i'),
              if (info.you != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    info.isOwner
                        ? (l10n.instanceYouAreOwner)
                        : (l10n.instanceYouAreDelegate),
                    key: const ValueKey('instance-you'),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              if (info.claimable) ...[
                const Divider(),
                Text(
                  l10n.instanceClaimTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.instanceClaimBody,
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton(
                  key: const ValueKey('instance-claim'),
                  onPressed: _busy ? null : _claim,
                  child: Text(l10n.instanceClaimButton),
                ),
              ],
              if (info.owners.isNotEmpty) ...[
                const Divider(),
                Text(
                  l10n.instanceDelegatesTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.instanceDelegatesHelp,
                ),
                if (info.delegates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: Text(
                      l10n.instanceDelegatesNone,
                      key: const ValueKey('instance-delegates-none'),
                    ),
                  ),
                for (var i = 0; i < info.delegates.length; i++)
                  _person(
                    info.delegates[i],
                    keyId: 'delegate-$i',
                    action: info.isOwner
                        ? IconButton(
                            key: ValueKey('instance-withdraw-$i'),
                            tooltip:
                                l10n.instanceDelegateWithdraw,
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: _busy
                                ? null
                                : () => _withdraw(info.delegates[i]),
                          )
                        : null,
                  ),
              ],
              if (info.isOwner) ...[
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  key: const ValueKey('instance-delegate-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  label: l10n.instanceDelegateFieldLabel,
                  onSubmitted: (_) => _busy ? null : _delegate(),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.tonal(
                  key: const ValueKey('instance-delegate-add'),
                  onPressed: _busy ? null : _delegate,
                  child: Text(l10n.instanceDelegateAdd),
                ),
              ],
              if (_outcome != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _outcome!,
                  key: const ValueKey('instance-outcome'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
