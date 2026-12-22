// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup page of a country with a national e-invoicing channel: which of
// the two steps before live issuing is done and which is missing, for each
// issuer of the business: the test the platform accepted, and the production
// authorisation the installation's operator recorded.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/instance/national_channels.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/national_channel_provider.dart';

/// The issuers of the business in hand, each with what is missing.
class NationalChannelStatus extends ConsumerWidget {
  const NationalChannelStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<NationalChannelIssuer>>.part(
    value: ref.watch(businessNationalChannelsProvider),
    onRetry: () => ref.invalidate(businessNationalChannelsProvider),
    data: (issuers) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, issuer) in issuers.indexed) ...[_IssuerSteps(index: index, issuer: issuer), const FormGap()],
      ],
    ),
  );
}

/// The two steps of one [issuer].
class _IssuerSteps extends StatelessWidget {
  const _IssuerSteps({required this.index, required this.issuer});

  final int index;
  final NationalChannelIssuer issuer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final day = issuer.authorisedOn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [issuer.name, issuer.taxNumbers].where((s) => s.isNotEmpty).join(' · '),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          issuer.tested ? l10n.nationalChannelsTested : l10n.nationalChannelsNotTested,
          key: ValueKey('national-channel-test-$index'),
        ),
        Text(
          switch (issuer.state) {
            NationalChannelState.authorised => l10n.nationalChannelsAuthorised,
            NationalChannelState.keptOpen => l10n.nationalChannelsKeptOpen,
            NationalChannelState.changed => l10n.nationalChannelsChanged,
            NationalChannelState.waiting => l10n.nationalChannelsWaiting,
          },
          key: ValueKey('national-channel-state-$index'),
        ),
        if (day != null && issuer.state == NationalChannelState.authorised)
          Text(l10n.nationalChannelsEvidence(issuer.reference, appFormatOf(context).calendarDay(day))),
      ],
    );
  }
}
