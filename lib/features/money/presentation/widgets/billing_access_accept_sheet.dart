// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 B2 -- the account's door to a billing customer's access: the code a
// business handed out is previewed (who invites, in whose name the invoices are
// made out), then accepted. An unusable code gets ONE answer, whatever made it
// unusable (DKH01); a lost connection claims nothing. Accepting creates no
// membership: the documents appear apart in Me › Finances.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../application/billing_access_commands.dart';
import '../../domain/billing_access.dart';
import 'billing_access_texts.dart';

/// Opens the sheet; true when a grant was accepted (the caller reloads), however the sheet was put away after that.
Future<bool> showBillingAccessAccept(BuildContext context, {required BillingAccessCommands commands}) async {
  var accepted = false;
  await showTask<void>(
    context,
    size: TaskSize.standard,
    builder: (_) => _AcceptSheet(commands: commands, onAccepted: () => accepted = true),
  );
  return accepted;
}

class _AcceptSheet extends StatefulWidget {
  const _AcceptSheet({required this.commands, required this.onAccepted});

  final BillingAccessCommands commands;
  final VoidCallback onAccepted;

  @override
  State<_AcceptSheet> createState() => _AcceptSheetState();
}

class _AcceptSheetState extends State<_AcceptSheet> {
  final _code = TextEditingController();
  BillingAccessPreview? _preview;
  String? _problem;
  bool _busy = false;
  bool _accepted = false;
  String _business = '';

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await widget.commands.preview(_code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = billingAccessProblemText(context.l10n, outcome);
      _preview = switch (outcome) {
        CommandDone(:final value) => value,
        _ => null,
      };
    });
  }

  Future<void> _accept() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await widget.commands.accept(_code.text);
    if (outcome is CommandDone) widget.onAccepted();
    if (!mounted) return;
    // the code has done its work: putting the sheet away loses nothing any more
    if (outcome is CommandDone) TaskSession.maybeOf(context)?.completed();
    setState(() {
      _busy = false;
      _problem = billingAccessProblemText(context.l10n, outcome);
      if (outcome is CommandDone) {
        _accepted = true;
        _business = preview.workspaceName;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final preview = _preview;
    return MeSheet(
      key: const ValueKey('billing-access-accept-sheet'),
      title: l10n.billingAccessEnterTitle,
      tools: [HelpDot(l10n.billingAccessEnter, anchor: MoneyHelpAnchor.moneyBilledToYou)],
      closeKey: const ValueKey('billing-access-cancel'),
      reading: _busy,
      button: _accepted
          ? null
          : preview == null
          ? FilledButton(
              key: const ValueKey('billing-access-check'),
              onPressed: _busy ? null : _check,
              child: Text(l10n.billingAccessCheck),
            )
          : FilledButton(
              key: const ValueKey('billing-access-accept'),
              onPressed: _busy ? null : _accept,
              child: Text(l10n.billingAccessAccept),
            ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_accepted)
              Text(
                l10n.billingAccessAccepted(_business),
                key: const ValueKey('billing-access-done'),
              )
            else ...[
              Text(l10n.billingAccessEnterIntro),
              const FormGap(),
              AppTextField(
                key: const ValueKey('billing-access-code-field'),
                controller: _code,
                label: l10n.spaceScanField,
                enabled: preview == null && !_busy,
                autofocus: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                onSubmitted: (_) => _check(),
              ),
              if (preview != null) ...[
                const FormGap(),
                Text(
                  preview.billedAs.isEmpty
                      ? l10n.billingAccessPreviewUnnamed(preview.workspaceName)
                      : l10n.billingAccessPreviewLine(preview.workspaceName, preview.billedAs),
                  key: const ValueKey('billing-access-preview'),
                ),
                if (preview.accepted) Text(l10n.billingAccessAlreadyHeld),
              ],
            ],
            if (_problem case final problem?) ...[
              const FormGap.small(),
              Text(
                problem,
                key: const ValueKey('billing-access-problem'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
