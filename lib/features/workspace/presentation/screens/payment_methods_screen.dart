// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/country/country_catalog.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../application/save_payment_instructions.dart';
import '../../domain/payment_instructions.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/payment_instructions_fields.dart';

/// The workspace's manual PAYMENT METHODS (#155/#192, extracted to its
/// own screen in #486): what members see on an unpaid statement — IBAN,
/// PayPal, Wero, Lydia, Wise and the payment reference hint. All
/// optional; empty fields render nothing. Reached from Settings →
/// Administration and from Workspace settings → Payments & billing.
class PaymentMethodsScreen extends ConsumerStatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  ConsumerState<PaymentMethodsScreen> createState() =>
      _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState
    extends ConsumerState<PaymentMethodsScreen> {
  /// Seeded once, from the first workspace row that arrives.
  PaymentInstructionsDraft? _draft;
  bool _busy = false;

  /// #4646 -- what is stored: Save is offered, and leaving asks, only while the fields differ from it.
  PaymentInstructions? _stored;

  bool get _dirty => switch ((_draft, _stored)) {
    (final draft?, final stored?) => !mapEquals(draft.value.toDb(), stored.toDb()),
    _ => false,
  };

  @override
  void dispose() {
    _draft?.dispose();
    super.dispose();
  }

  Future<void> _save(String workspaceId, PaymentInstructions value) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'payment instructions save failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        // #4647 -- a payment detail the server refuses shows under its field; nothing was saved
        final draft = _draft;
        final save = ref.read(savePaymentInstructionsProvider);
        if (draft != null && !await draft.savedOrShown(() => save.save(workspaceId, value))) return;
        ref.invalidate(myWorkspacesProvider);
        if (!mounted) return;
        setState(() => _stored = value);
        AppSnack.success(
          context,
          l10n.workspaceSettingsSaved,
        );
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4649 -- loading, a failed read with Try again, and no business are three pictures, never one spinner
    final standIn = readsStandIn(ref, [currentWorkspaceProvider]);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (standIn != null || workspace == null) {
      return Scaffold(
        appBar: pageBar(context,
          title: l10n.paymentInstructionsTitle,
        ),
        body: standIn ?? const SizedBox.shrink(),
      );
    }
    final stored = _stored ??= PaymentInstructions.fromDb(workspace.paymentInstructions);
    final draft = _draft ??= PaymentInstructionsDraft(stored);
    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      refreshOn: draft.changes,
      child: Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title:
            PageTitle(l10n.paymentInstructionsTitle),
        actions: [
          HelpDot(
            l10n.eventTypePayment,
            anchor: HelpAnchor.paymentsMethods,
          ),
        ],
      ),
      // #4644 -- three sections, each name beside its card at the desk; Save in the page's action bar
      body: Builder(
        builder: (context) {
          final groups = PaymentInstructionsGroups(
            draft: draft,
            countryCode: workspace.countryCode,
            enabled: !_busy,
          );
          return SectionedPage(
            id: 'payment-methods',
            header: [
              Text(
                l10n.paymentInstructionsHelper,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const FormGap.large(),
            ],
            sections: [
              PageSection(
                id: 'bank',
                title: l10n.paymentSectionBank,
                description: l10n.paymentSectionBankDesc,
                padded: true,
                children: groups.bank(context),
              ),
              PageSection(
                id: 'wallets',
                title: l10n.paymentSectionWallets,
                description: l10n.paymentSectionWalletsDesc,
                padded: true,
                children: groups.wallets(context),
              ),
              PageSection(
                id: 'reference',
                title: l10n.paymentSectionReference,
                description: l10n.paymentSectionReferenceDesc,
                padded: true,
                children: groups.reference(context),
              ),
            ],
            actions: [
              // #4646 -- offered only when a field differs from what is stored
              ListenableBuilder(
                listenable: draft.changes,
                builder: (context, _) => FilledButton(
                  key: const ValueKey('payment-methods-save'),
                  onPressed: _busy || !_dirty
                      ? null
                      // #4647 -- a refused field shows its problem under itself and nothing is saved
                      : () async {
                          if (draft.accepted(CountryCatalog.byCode(workspace.countryCode).scheme)) {
                            await _save(workspace.id, draft.value);
                          }
                        },
                  child: Text(l10n.commonSave),
                ),
              ),
            ],
          );
        },
      ),
    ),
    );
  }
}
