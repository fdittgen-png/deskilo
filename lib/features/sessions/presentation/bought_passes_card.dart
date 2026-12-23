// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes a person bought online, on "What I hold" and in their class directory: until when a withdrawal notice can be
// sent for each, the action with its confirmation, and the acknowledgement of a notice sent, which stays readable here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/presentation/widgets/withdrawal_words.dart';
import '../../money/providers/withdrawal_providers.dart';
import '../providers/session_holding_providers.dart' show memberSessionHoldingsProvider;

/// The passes the signed-in person bought online in [workspace], or (null) in every business. Nothing shows while there
/// is none; a read that failed says so.
class BoughtPassesCard extends ConsumerWidget {
  const BoughtPassesCard({super.key, required this.workspace});

  final String? workspace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(boughtPassesProvider(workspace));
    if (value.hasError && !value.hasValue) {
      return ReadFailureBanner(
        key: const ValueKey('bought-passes-failed'),
        error: value.error!,
        retryKey: const ValueKey('bought-passes-retry'),
        onRetry: () => ref.invalidate(boughtPassesProvider(workspace)),
      );
    }
    final passes = value.value ?? const <BoughtPass>[]; // empty-ok: a failed read is shown above; this is the wait
    if (passes.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    return KitCard(
      key: const ValueKey('bought-passes'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: KitLabel(l10n.boughtPassesTitle)),
            HelpDot(l10n.boughtPassesTitle, anchor: HelpAnchor.passWithdrawal),
          ]),
          for (final p in passes) ...[
            const SizedBox(height: AppSpacing.sm),
            Text([p.pass, p.seller].where((s) => s.isNotEmpty).join(' · '), style: Theme.of(context).textTheme.titleSmall),
            if (p.notice case final notice?)
              for (final line in withdrawalLines(l10n, format, notice)) Text(line)
            else if (withdrawalOfPurchase(l10n, format, p) case final terms?)
              Text(terms),
            if (p.canSend)
              TextButton(
                key: ValueKey('bought-pass-withdraw-${p.purchaseId}'),
                onPressed: () => unawaited(_withdraw(context, ref, p, format)),
                child: Text(l10n.withdrawAction),
              ),
          ],
        ],
      ),
    );
  }

  /// Opens the confirmation; the lists are read again once it closed on a notice the server kept.
  Future<void> _withdraw(BuildContext context, WidgetRef ref, BoughtPass pass, AppFormat format) async {
    final port = ref.read(withdrawalPortProvider(workspace));
    final sent = await showAppDialog<bool>(
      context: context,
      builder: (_) => WithdrawDialog(pass: pass, port: port, format: format),
    );
    if (sent != true || !context.mounted) return;
    ref
      ..invalidate(boughtPassesProvider)
      ..invalidate(memberSessionHoldingsProvider);
  }
}

/// Confirms the withdrawal from [pass] and shows its acknowledgement. Pops true once the server kept the notice.
class WithdrawDialog extends StatefulWidget {
  const WithdrawDialog({super.key, required this.pass, required this.port, required this.format});

  final BoughtPass pass;
  final WithdrawalPort port;
  final AppFormat format;

  @override
  State<WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<WithdrawDialog> {
  final words = TextEditingController();

  /// One request per dialog: sent again after a dropped answer it is the same notice.
  final String request = newRequestId();
  WithdrawalNotice? received;
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    words.dispose();
    super.dispose();
  }

  Future<void> send() async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final notice = await sentRequests.send(
        request,
        () => widget.port.send(widget.pass.workspace,
            requestId: request, purchase: widget.pass.purchaseId, statement: words.text.trim()),
      );
      if (mounted) setState(() => received = notice);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'a withdrawal notice was not sent', error: e, stackTrace: st);
      if (mounted) setState(() => problem = knownRefusalText(context.l10n, e) ?? context.l10n.withdrawNotSent);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final material = MaterialLocalizations.of(context);
    final received = this.received;
    final pass = widget.pass;
    return AlertDialog(
      key: const ValueKey('withdraw'),
      title: Text(received == null ? l.withdrawAction : l.withdrawReceivedTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: received != null
              ? [for (final line in withdrawalLines(l, widget.format, received)) Text(line)]
              : [
                  Text(pass.pass, style: Theme.of(context).textTheme.titleMedium),
                  if (pass.terms.state == WithdrawalTermsState.none)
                    Text(l.withdrawConfirmDecided)
                  else ...[
                    Text(l.withdrawConfirmEnds),
                    if (pass.upcoming > 0) Text(l.withdrawConfirmUpcoming(pass.upcoming)),
                    Text(l.withdrawConfirmUsed),
                  ],
                  const FormGap(),
                  AppTextField(controller: words, fieldKey: 'withdraw-words', label: l.withdrawWords, maxLength: withdrawalStatementMaxLength),
                  if (problem case final problem?)
                    Text(problem, key: const ValueKey('withdraw-problem'),
                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('withdraw-close'), onPressed: busy ? null : () => Navigator.pop(context, received != null),
            child: Text(received == null ? material.cancelButtonLabel : material.closeButtonLabel)),
        if (received == null)
          FilledButton(key: const ValueKey('withdraw-send'), onPressed: busy ? null : () => unawaited(send()),
              child: Text(l.withdrawSend)),
      ],
    );
  }
}
