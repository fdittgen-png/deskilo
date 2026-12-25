// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Under the access to a French platform: "Check the connection" says whose account it is, and the switch "Receive
// suppliers' invoices" with how it stands. The first good check of the business's own live account turns the switch on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/einvoice_receiving.dart';
import '../../providers/einvoice_receiving_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';

/// The check of the connection and the switch of receiving, for the business [workspace].
class EInvoiceReceivingSection extends ConsumerStatefulWidget {
  const EInvoiceReceivingSection({super.key, required this.workspace, required this.unsaved});

  final Workspace workspace;

  /// Whether the business is the test side of another: receiving does not come along to it.
  bool get copy => workspace.isDevelopment && workspace.pairId.isNotEmpty;

  /// Whether the form above holds something that is not saved: the check would ask with the stored access instead.
  final bool unsaved;

  @override
  ConsumerState<EInvoiceReceivingSection> createState() => _EInvoiceReceivingSectionState();
}

class _EInvoiceReceivingSectionState extends ConsumerState<EInvoiceReceivingSection> {
  /// What the last check found; null before one.
  EInvoiceConnection? _connection;

  /// Whether the last check turned receiving on.
  bool _turnedOn = false;
  bool _busy = false;

  /// Whether the section still stands and shows the business [id]: what was asked for one business is neither done nor
  /// said for another one.
  bool _shows(String id) => mounted && widget.workspace.id == id;

  /// Checks the connection, and turns receiving on where this check is the one that does.
  Future<void> _check() async {
    final port = ref.read(eInvoiceTransmissionsProvider);
    // read once, before the first wait: the page may show another business when the platform answers
    final id = widget.workspace.id;
    final copy = widget.copy;
    final deliveryOn = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.einvoiceCustomerDelivery);
    setState(() {
      _busy = true;
      _connection = null;
      _turnedOn = false;
    });
    var starts = false;
    await runGuarded(
      context,
      domain: 'money',
      message: 'e-invoice connection check failed',
      errorText: context.l10n.einvoiceConnectionCheckFailed,
      action: () async {
        final found = await port.checkEInvoiceConnection(id);
        if (!_shows(id)) return;
        setState(() => _connection = found);
        // read again: another person may have turned it on or off meanwhile
        starts = deliveryOn &&
            checkTurnsReceivingOn(
              connection: found,
              receiving: await port.fetchEInvoiceReceiving(id),
              copy: copy,
            );
      },
    );
    var turned = false;
    if (starts && _shows(id)) turned = await _set(id, on: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _turnedOn = turned && _shows(id);
    });
  }

  /// Turns receiving on or off for the business [id]; a refusal is said in words and leaves it as it was.
  Future<bool> _set(String id, {required bool on}) async {
    final port = ref.read(eInvoiceTransmissionsProvider);
    final done = await runGuarded(
      context,
      domain: 'money',
      message: 'receiving e-invoices switch failed',
      errorText: context.l10n.einvoiceReceivingNotChanged,
      action: () => port.setEInvoiceReceiving(id, on: on),
    );
    if (mounted) ref.invalidate(eInvoiceReceivingProvider(id));
    return done;
  }

  /// The person's own turn of the switch.
  Future<void> _switched(bool on) async {
    setState(() {
      _busy = true;
      _turnedOn = false;
    });
    await _set(widget.workspace.id, on: on);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mayManage = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageIntegrations);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap.large(),
        Semantics(
          header: true,
          child: Text(l10n.einvoiceReceivingTitle, style: Theme.of(context).textTheme.titleSmall),
        ),
        const FormGap.small(),
        if (!mayManage)
          Text(l10n.einvoiceReceivingNoRight, key: const ValueKey('einvoice-receiving-no-right'))
        else if (widget.unsaved)
          Text(l10n.einvoiceConnectionSaveFirst, key: const ValueKey('einvoice-connection-save-first')),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('einvoice-connection-check'),
            onPressed: mayManage && !widget.unsaved && !_busy ? _check : null,
            child: Text(l10n.einvoiceConnectionCheck),
          ),
        ),
        // a stored access was checked, not the one being typed
        if (_connection case final found? when !widget.unsaved) _ConnectionResult(found),
        if (_turnedOn)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: InlineBanner(
              key: const ValueKey('einvoice-receiving-turned-on'),
              icon: Icons.move_to_inbox_outlined,
              severity: InlineBannerSeverity.info,
              text: l10n.einvoiceReceivingTurnedOn,
            ),
          ),
        const FormGap(),
        if (widget.copy) Text(l10n.einvoiceReceivingCopy, key: const ValueKey('einvoice-receiving-copy')),
        switch (ref.watch(eInvoiceReceivingProvider(widget.workspace.id))) {
          AsyncValue(hasValue: true, :final value?) => _ReceivingSwitch(
            receiving: value,
            onSwitched: mayManage && !_busy ? _switched : null,
          ),
          AsyncError(:final error) => ReadFailureBanner(
            key: const ValueKey('einvoice-receiving-failed'),
            error: error,
            onRetry: () => ref.invalidate(eInvoiceReceivingProvider(widget.workspace.id)),
          ),
          _ => const LoadingView(),
        },
      ],
    );
  }
}

/// The words of a check: whose account it is and which kind, or why there is no connection and what to do.
class _ConnectionResult extends StatelessWidget {
  const _ConnectionResult(this.found);

  final EInvoiceConnection found;

  /// The sentence of a connection, or of its [EInvoiceConnection.failure].
  String _said(AppLocalizations l10n) => switch (found.failure) {
    null => switch (found.companyName) {
      final company? => l10n.einvoiceConnectionAs(company),
      null => l10n.einvoiceConnectionConnected,
    },
    ConnectionFailure.accessRefused => l10n.einvoiceConnectionAccessRefused,
    ConnectionFailure.notReachable => l10n.einvoiceConnectionNotReachable,
    ConnectionFailure.unexpectedAnswer => l10n.einvoiceConnectionUnexpected,
    ConnectionFailure.notAllowed => l10n.einvoiceReceivingNoRight,
    ConnectionFailure.incomplete => l10n.refusalReceivingIncomplete,
    ConnectionFailure.notYet => l10n.einvoiceConnectionNotYet,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormGap.small(),
          Text(_said(l10n), key: const ValueKey('einvoice-connection-result')),
          if (found.live case final live? when found.failure == null)
            Text(live ? l10n.einvoiceConnectionLive : l10n.einvoiceConnectionTest),
          if (found.ofAnotherCompany) ...[
            const FormGap.small(),
            InlineBanner(
              key: const ValueKey('einvoice-connection-other-company'),
              icon: Icons.warning_amber_outlined,
              text: l10n.einvoiceConnectionOtherCompany,
            ),
          ],
        ],
      ),
    );
  }
}

/// The switch "Receive suppliers' invoices"; on, it says when the platform was last asked and what went wrong.
class _ReceivingSwitch extends ConsumerWidget {
  const _ReceivingSwitch({required this.receiving, required this.onSwitched});

  final EInvoiceReceiving receiving;

  /// Null while it cannot be changed.
  final ValueChanged<bool>? onSwitched;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final deliveryOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.einvoiceCustomerDelivery);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HelpRow.toggle(
          key: const ValueKey('einvoice-receiving-switch'),
          title: l10n.einvoiceReceivingSwitch,
          topic: l10n.helpTopicEinvoice,
          anchor: HelpAnchor.einvoiceOverview,
          contentPadding: EdgeInsets.zero,
          subtitle: Text(
            deliveryOn
                ? l10n.einvoiceReceivingSwitchHelp
                : l10n.refusalReceivingFeatureOff(l10n.featureEinvoiceCustomerDeliveryTitle),
          ),
          value: receiving.receiving,
          // with the function off it can still be turned off
          onChanged: deliveryOn || receiving.receiving ? onSwitched : null,
        ),
        if (receiving.receiving) ...[
          Text(
            switch (receiving.lastAskedAt) {
              final asked? => l10n.einvoiceReceivingLastAsked(appFormatOf(context).dateTime(asked)),
              null => l10n.einvoiceReceivingNotAskedYet,
            },
          ),
          if (receiving.problem case final problem?)
            Text(
              switch (problem) {
                ReceivingProblem.accessRefused => l10n.einvoiceReceivingProblemAccess,
                ReceivingProblem.notReachable => l10n.einvoiceReceivingProblemReach,
                ReceivingProblem.addressRefused => l10n.einvoiceReceivingProblemAddress,
                ReceivingProblem.notFinished => l10n.einvoiceReceivingProblemUnfinished,
              },
              key: const ValueKey('einvoice-receiving-problem'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ],
    );
  }
}
