// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The installation's operator: which businesses issue through a national
// e-invoicing channel, the ones that still issue without evidence first, and
// the form that records a production authorisation. The server refuses anyone
// else, and a change without the second factor.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/instance/national_channels.dart';
import '../../../core/instance/national_channels_providers.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../providers/mcp_providers.dart';
import 'widgets/second_factor_sheet.dart';

/// Longest reference the server keeps: a reference fits, a key does not.
const _referenceMax = 100;

/// The form's reference field, by its key.
const _referenceField = 'reference';

/// Opens the operator's national channels as a task.
Future<void> showNationalChannelsSheet(BuildContext context) =>
    showTask<void>(context, size: TaskSize.standard, builder: (_) => const NationalChannelsScreen());

/// The issuers of the installation and where live issuing stands for each.
@visibleForTesting
class NationalChannelsScreen extends ConsumerWidget {
  const NationalChannelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(context, title: l10n.nationalChannelsTitle),
      body: AsyncReadBody<List<NationalChannelIssuer>>(
        value: ref.watch(nationalChannelIssuersProvider),
        onRetry: () => ref.invalidate(nationalChannelIssuersProvider),
        data: (issuers) => ListView(
          padding: AppSpacing.lgAll,
          children: [
            Text(l10n.nationalChannelsIntro),
            const FormGap(),
            if (issuers.isEmpty) Text(l10n.nationalChannelsEmpty, key: const ValueKey('national-channels-empty')),
            for (final (index, issuer) in issuers.indexed)
              _IssuerTile(key: ValueKey('national-channel-$index'), issuer: issuer),
          ],
        ),
      ),
    );
  }
}

/// One issuer: who, through which channel, its state, and the way to record.
class _IssuerTile extends ConsumerWidget {
  const _IssuerTile({super.key, required this.issuer});

  final NationalChannelIssuer issuer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final day = issuer.authorisedOn;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(issuer.name, style: Theme.of(context).textTheme.titleSmall),
          Text([issuer.country, issuer.taxNumbers].where((s) => s.isNotEmpty).join(' · ')),
          Text(switch (issuer.state) {
            NationalChannelState.authorised => l10n.nationalChannelsAuthorised,
            NationalChannelState.keptOpen => l10n.nationalChannelsKeptOpen,
            NationalChannelState.changed => l10n.nationalChannelsChanged,
            NationalChannelState.waiting => l10n.nationalChannelsWaiting,
          }),
          Text(issuer.tested ? l10n.nationalChannelsTested : l10n.nationalChannelsNotTested),
          if (day != null) Text(l10n.nationalChannelsEvidence(issuer.reference, appFormatOf(context).calendarDay(day))),
          if (issuer.recordable)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: ValueKey('national-channel-record-${issuer.workspaceId}'),
                onPressed: () => _record(context, ref),
                child: Text(l10n.nationalChannelsRecord),
              ),
            ),
        ],
      ),
    );
  }

  /// Asks for the second factor when this session has none, then opens the form.
  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final review = ref.read(eligibilityReviewProvider);
    var verified = false;
    await runGuarded(
      context,
      domain: 'instance',
      message: 'second factor state read failed',
      action: () async => verified = (await review.secondFactor()).aal2,
    );
    if (!context.mounted) return;
    if (!verified) {
      verified = await showTask<bool>(context, size: TaskSize.standard, builder: (_) => SecondFactorSheet(review: review)) ?? false;
    }
    if (!verified || !context.mounted) return;
    await showNationalChannelForm(
      context,
      issuer: issuer,
      channels: ref.read(nationalChannelAuthorisationsProvider),
      today: ref.read(clockProvider).now(),
      onSaved: () => ref.invalidate(nationalChannelIssuersProvider),
    );
  }
}

/// The form of one production authorisation: its reference and its day, for
/// the [issuer] and the connection the operator was shown.
@visibleForTesting
Future<bool> showNationalChannelForm(
  BuildContext context, {
  required NationalChannelIssuer issuer,
  required NationalChannelAuthorisations channels,
  required DateTime today,
  required VoidCallback onSaved,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({_referenceField: ''});
  DateTime? day;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.nationalChannelsRecord,
      submitLabel: l10n.nationalChannelsRecord,
      submitKey: const ValueKey('national-channel-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text(_referenceField).trim().isEmpty) _referenceField: l10n.nationalChannelsReferenceNeeded,
        if (day == null) 'day': l10n.nationalChannelsDayNeeded,
      },
      onSubmit: () => guardSave(
        domain: 'instance',
        message: 'national channel authorisation record failed',
        action: () async {
          await channels.authorise(issuer, reference: fields.text(_referenceField), authorisedOn: day!);
          onSaved();
        },
        problem: (error) => knownRefusalText(l10n, error) ?? l10n.nationalChannelsNotSaved,
      ),
      builder: (context, refresh) => [
        Text(l10n.nationalChannelsFormIntro(issuer.name, issuer.taxNumbers)),
        const FormGap(),
        AppTextField(
          key: const ValueKey('national-channel-reference'),
          controller: fields[_referenceField],
          fieldKey: _referenceField,
          label: l10n.nationalChannelsReference,
          helper: l10n.nationalChannelsReferenceHelper,
          maxLength: _referenceMax,
          textInputAction: TextInputAction.next,
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('national-channel-day'),
          fieldKey: 'day',
          label: l10n.nationalChannelsDay,
          value: day,
          last: today,
          isRequired: true,
          onChanged: (read) => day = read.date,
        ),
      ],
    ),
  );
}
