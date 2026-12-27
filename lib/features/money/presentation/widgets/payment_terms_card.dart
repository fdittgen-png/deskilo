// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #881 — the payment conditions a member's documents print: the
// workspace's default, the member's own keys on top. The member sees
// them and cannot change them; an admin holding paymentTermsEdit
// REQUESTS a change, which validators decide (payment_terms_change) —
// the override is written on confirm, never here.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../events/providers/event_providers.dart';
import '../../domain/payment_term_profile.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/payment_term_profile_providers.dart';
import '../payment_term_profile_names.dart';

class PaymentTermsCard extends ConsumerWidget {
  const PaymentTermsCard({super.key, required this.member, required this.isSelf});

  final Member member;
  final bool isSelf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final legal = InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {});
    final effective = PaymentTerms.ofLegal(legal).mergedWith(member.paymentTerms);
    final overridden = member.paymentTerms != null;
    final me = ref.watch(myMemberProvider).value;
    final perms = ref.watch(myPermissionsProvider);
    final canRequest = !isSelf &&
        ((me?.actsAsOwner ?? false) ||
            perms.contains(WorkspacePermission.paymentTermsEdit));
    final rows = <(String, String)>[
      (l10n.paymentTermsFieldTerms, effective.paymentTerms),
      (l10n.paymentTermsFieldEscompte,
          effective.escompte),
      (l10n.paymentTermsFieldLatePenalty,
          effective.latePenalty),
      (l10n.paymentTermsFieldRecovery,
          effective.recoveryIndemnity),
    ].where((r) => r.$2.trim().isNotEmpty).toList();
    return Card(
      key: const ValueKey('payment-terms-card'),
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.request_quote_outlined),
              const SizedBox(width: AppSpacing.sm),
              // on a phone the chip goes under the title where the two do not fit side by side
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    Text(l10n.paymentTermsTitle, style: theme.textTheme.titleMedium),
                    ReadOnlyChip(
                      key: ValueKey('payment-terms-${overridden ? 'member' : 'workspace'}'),
                      label: overridden ? l10n.paymentTermsOverridden : l10n.paymentTermsInherited,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ]),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(l10n.paymentTermsNone,
                    style: theme.textTheme.bodySmall),
              ),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.$1, style: theme.textTheme.labelMedium),
                    Text(row.$2, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            // #4522 -- the profile the member's invoices are due after
            if (ref.watch(paymentTermProfilesOnProvider))
              _MemberProfile(member: member, canRequest: canRequest),
            const SizedBox(height: AppSpacing.sm),
            if (isSelf)
              Text(
                l10n.paymentTermsMemberNote,
                style: theme.textTheme.bodySmall,
              )
            else if (canRequest)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  key: const ValueKey('payment-terms-edit'),
                  onPressed: () => _showPaymentTermsRequestSheet(
                    context,
                    member: member,
                    workspaceTerms: PaymentTerms.ofLegal(legal),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l10n.paymentTermsEdit),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The request: the member's own keys (empty = keep the workspace's
/// wording), a reason, and "inherit again" — submitted as a
/// payment_terms_change event for validators.
Future<void> _showPaymentTermsRequestSheet(
  BuildContext context, {
  required Member member,
  required PaymentTerms workspaceTerms,
}) =>
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _RequestSheet(member: member, workspaceTerms: workspaceTerms),
    );

class _RequestSheet extends ConsumerStatefulWidget {
  const _RequestSheet({required this.member, required this.workspaceTerms});

  final Member member;
  final PaymentTerms workspaceTerms;

  @override
  ConsumerState<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<_RequestSheet> {
  late final TextEditingController _terms;
  late final TextEditingController _escompte;
  late final TextEditingController _late;
  late final TextEditingController _recovery;
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final own = widget.member.paymentTerms ?? PaymentTerms.empty;
    _terms = TextEditingController(text: own.paymentTerms);
    _escompte = TextEditingController(text: own.escompte);
    _late = TextEditingController(text: own.latePenalty);
    _recovery = TextEditingController(text: own.recoveryIndemnity);
  }

  @override
  void dispose() {
    for (final c in [_terms, _escompte, _late, _recovery, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit({required bool inherit}) async {
    final l10n = context.l10n;
    final terms = inherit
        ? PaymentTerms.empty
        : PaymentTerms(
            paymentTerms: _terms.text,
            escompte: _escompte.text,
            latePenalty: _late.text,
            recoveryIndemnity: _recovery.text,
          );
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'payment terms request failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(eventRepositoryProvider).requestPaymentTermsChange(
            widget.member.id,
            terms: terms,
            reason: _reason.text.trim(),
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    ref.invalidate(eventsProvider);
    Navigator.of(context).pop();
    AppSnack.success(
        context,
        l10n.paymentTermsRequested);
  }

  Widget _field(TextEditingController c, String keySuffix, String label,
          String hint) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: AppTextField(
          key: ValueKey('payment-terms-$keySuffix'),
          controller: c,
          label: label,
          maxLines: null,
          enabled: !_busy,
          hint: hint.isEmpty ? null : hint,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final w = widget.workspaceTerms;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.paymentTermsRequestTitle,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.paymentTermsRequestHint,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              _field(_terms, 'terms',
                  l10n.paymentTermsFieldTerms, w.paymentTerms),
              _field(_escompte, 'escompte',
                  l10n.paymentTermsFieldEscompte,
                  w.escompte),
              _field(_late, 'late-penalty',
                  l10n.paymentTermsFieldLatePenalty,
                  w.latePenalty),
              _field(_recovery, 'recovery',
                  l10n.paymentTermsFieldRecovery,
                  w.recoveryIndemnity),
              _field(_reason, 'reason',
                  l10n.reservationDeleteReasonLabel, ''),
              FilledButton(
                key: const ValueKey('payment-terms-submit'),
                onPressed: _busy ? null : () => _submit(inherit: false),
                child: Text(l10n.paymentTermsSubmit),
              ),
              if (widget.member.paymentTerms != null)
                TextButton(
                  key: const ValueKey('payment-terms-inherit'),
                  onPressed: _busy ? null : () => _submit(inherit: true),
                  child: Text(l10n.paymentTermsUseDefault),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// #4522 -- the profile [member]'s invoices are due after (its own, else the business's default), and for an authorised admin the
/// request for another one: a payment_terms_change that validators decide, as the clause texts are.
class _MemberProfile extends ConsumerStatefulWidget {
  const _MemberProfile({required this.member, required this.canRequest});

  final Member member;
  final bool canRequest;

  @override
  ConsumerState<_MemberProfile> createState() => _MemberProfileState();
}

class _MemberProfileState extends ConsumerState<_MemberProfile> {
  String? _chosen;
  bool _touched = false;

  Future<void> _request(String? profileId) async {
    final l10n = context.l10n;
    final problem = await ref.read(paymentTermProfileCommandsProvider).requestMemberProfile(widget.member.id, profileId: profileId);
    if (!mounted) return;
    if (problem != null) {
      AppSnack.error(context, l10n.paymentTermProfileSaveFailed);
      return;
    }
    ref.invalidate(eventsProvider);
    AppSnack.success(context, l10n.paymentTermsRequested);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ws = widget.member.workspaceId;
    final all = ref.watch(paymentTermProfilesProvider(ws)).value ?? const <PaymentTermProfile>[]; // empty-ok: no profile, nothing to name
    final own = ref.watch(memberPaymentTermProfileProvider((workspaceId: ws, memberId: widget.member.id))).value;
    final shown = all.where((p) => p.id == own).firstOrNull ?? all.where((p) => p.isDefault).firstOrNull;
    final active = activePaymentTermProfiles(all);
    final chosen = _touched ? _chosen : own;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shown != null)
            Text(
              l10n.paymentTermProfileOfMember(paymentTermProfileName(l10n, shown)),
              key: const ValueKey('payment-terms-profile'),
            ),
          if (widget.canRequest && active.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            AppDropdownField<String?>(
              key: const ValueKey('payment-terms-profile-pick'),
              label: l10n.paymentTermProfileField,
              value: active.any((p) => p.id == chosen) ? chosen : null,
              items: [(null, l10n.paymentTermProfileFollowDefault), for (final p in active) (p.id, paymentTermProfileName(l10n, p))],
              onChanged: (v) => setState(() {
                _chosen = v;
                _touched = true;
              }),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                key: const ValueKey('payment-terms-profile-request'),
                onPressed: !_touched || _chosen == own ? null : () => _request(_chosen),
                child: Text(l10n.paymentTermProfileRequest),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
