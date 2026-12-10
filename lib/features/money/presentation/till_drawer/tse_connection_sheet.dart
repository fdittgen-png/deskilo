// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the owner connects the business's cloud TSE (fiskaly SIGN DE): the TSS's id, test or live, and the three
// secrets fiskaly gave them (the API key, the API secret, the TSS's admin PIN). The secrets go to the server once, are
// kept there out of reach, and never come back: the sheet shows which are set, never their values; a blank one keeps
// what is set. Only the owner connects; who manages the sites sees the status. #4630: without the right to connect the
// sheet is the status alone, with the sentence saying who connects: no field to fill in first.
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/tse_connection.dart';
import '../till_text.dart';

const _tssField = 'tss_id';
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// The connection sheet for [status]; true once the owner connected. [connect] is the owner's act (null: read only).
Future<bool> showTseConnectionSheet(
  BuildContext context, {
  required TseStatus status,
  Future<TseStatus> Function(
    String tssId,
    TseEnvironment environment,
    Map<String, String> secrets,
  )?
  connect,
}) {
  final l10n = context.l10n;
  final act = connect;
  if (act == null) return _showStatus(context, status);
  final fields = FormControllers({
    _tssField: status.tssId,
    for (final k in TseSecret.values) k.wire: '',
  });
  // a new connection starts on the test TSS; the owner chooses live
  var environment = status.environment ?? TseEnvironment.test;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillTseConnectionTitle,
      submitLabel: l10n.tillTseConnect,
      submitKey: const ValueKey('tse-connect-submit'),
      onDispose: fields.dispose,
      validate: () => {
        if (!_uuid.hasMatch(fields[_tssField].text.trim()))
          _tssField: l10n.tillTseTssInvalid,
        if (!status.connected)
          for (final k in TseSecret.values)
            if (fields[k.wire].text.trim().isEmpty)
              k.wire: l10n.tillTseSecretMissing,
      },
      onSubmit: () async {
        try {
          await act(fields[_tssField].text.trim(), environment, {
            for (final k in TseSecret.values) k.wire: fields[k.wire].text,
          });
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'the TSE was not connected',
            error: e,
            stackTrace: st,
          );
          return tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        _StatusLine(status: status),
        const FormGap(),
        AppTextField(
          key: const ValueKey('tse-tss-id'),
          controller: fields[_tssField],
          fieldKey: _tssField,
          label: l10n.tillTseTssId,
        ),
        const FormGap(),
        AppChoiceChips<TseEnvironment>(
          key: const ValueKey('tse-environment'),
          choices: [
            AppChoice(
              value: TseEnvironment.test,
              label: l10n.tillTseTest,
              key: const ValueKey('tse-environment-test'),
            ),
            AppChoice(
              value: TseEnvironment.live,
              label: l10n.tillTseLive,
              key: const ValueKey('tse-environment-live'),
            ),
          ],
          selected: environment,
          onSelected: (e) {
            environment = e;
            refresh();
          },
        ),
        for (final k in TseSecret.values) ...[
          const FormGap(),
          AppTextField(
            key: ValueKey('tse-secret-${k.wire}'),
            controller: fields[k.wire],
            fieldKey: k.wire,
            obscureText: true,
            label: switch (k) {
              TseSecret.apiKey => l10n.tillTseApiKey,
              TseSecret.apiSecret => l10n.tillTseApiSecret,
              TseSecret.adminPin => l10n.tillTseAdminPin,
            },
            helper: status.secretsSet.contains(k.wire)
                ? l10n.tillTseSecretSet
                : null,
          ),
        ],
      ],
    ),
  );
}

/// #4630 -- the status for who may not connect: read, with who connects, and Close. Answers false: nothing was connected.
Future<bool> _showStatus(BuildContext context, TseStatus status) async {
  final l10n = context.l10n;
  await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillTseConnectionTitle,
      submitLabel: MaterialLocalizations.of(context).closeButtonLabel,
      submitKey: const ValueKey('tse-close'),
      onSubmit: () async => null,
      builder: (context, refresh) => [
        _StatusLine(status: status),
        const FormGap(),
        Text(l10n.tillTseOwnerOnly, key: const ValueKey('tse-owner-only')),
      ],
    ),
  );
  return false;
}

/// The TSE's state, with its help.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.status});

  final TseStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Text(
            key: const ValueKey('tse-status'),
            status.connected ? l10n.tillTseConnected(status.clients, status.openOutages) : l10n.tillTseNotConnected,
          ),
        ),
        HelpDot(l10n.tillTseConnectionTitle, anchor: MoneyHelpAnchor.moneyTillDrawerTse),
      ],
    );
  }
}
