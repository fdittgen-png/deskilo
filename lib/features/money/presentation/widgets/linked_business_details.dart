// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the record of a linked customer or supplier: what that business states about itself, and where the record differs.
// Nothing changes by itself; "Use theirs" saves the differences shown through the record's own save. The currency and
// whether the business charges VAT are for reading only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_party_link_commands.dart';
import '../../domain/business_link.dart';
import '../../domain/linked_details.dart';
import '../../providers/billing_customer_providers.dart';

/// Saves the differences in the record; answers the sentence of what went wrong, null when they are saved.
typedef UseTheirs = Future<String?> Function(List<DetailDifference> taken);

/// The details of the business behind the confirmed link [linkId], beside those of the record.
class LinkedBusinessDetails extends ConsumerStatefulWidget {
  const LinkedBusinessDetails({
    super.key,
    required this.linkId,
    required this.mine,
    required this.region,
    required this.onUse,
  });

  final String linkId;

  /// What the record has.
  final Map<LinkedDetail, String> mine;

  /// The region of the record, which goes when the address moves.
  final String region;

  /// Null for whoever may only read the record: the differences are shown without the button.
  final UseTheirs? onUse;

  @override
  ConsumerState<LinkedBusinessDetails> createState() => _LinkedBusinessDetailsState();
}

class _LinkedBusinessDetailsState extends ConsumerState<LinkedBusinessDetails> {
  bool _busy = false;
  String? _problem;

  /// What the last save wrote.
  List<LinkedDetail> _saved = const [];

  /// Saves [taken] and says which details were saved, or why none was.
  Future<void> _use(List<DetailDifference> taken) async {
    setState(() {
      _busy = true;
      _problem = null;
      _saved = const [];
    });
    final problem = await widget.onUse!(taken);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
      if (problem == null) _saved = [for (final d in taken) d.detail];
    });
  }

  @override
  Widget build(BuildContext context) {
    // the business's own details are true ones: while the app is being filmed they are neither read nor shown
    if (ref.watch(recordingPrivacyProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: ValueKey('linked-details-${widget.linkId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AsyncReadBody.part(
          value: ref.watch(businessCardProvider(widget.linkId)),
          retryKey: const ValueKey('linked-details-retry'),
          onRetry: () => ref.invalidate(businessCardProvider(widget.linkId)),
          refusal: (error) => isBillingPartyLinkRefusal(error) ? l10n.linkedDetailsUnread : null,
          data: (card) => _card(context, card),
        ),
        if (_problem case final problem?)
          _said(problem, const ValueKey('linked-details-problem'), color: theme.colorScheme.error),
        if (_saved.isNotEmpty)
          _said(
            l10n.linkedDetailsSaved([for (final d in _saved) _label(l10n, d)].join(', ')),
            const ValueKey('linked-details-saved'),
          ),
      ],
    );
  }

  /// What the last act came to, read out as it appears.
  Widget _said(String text, Key key, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Semantics(
      liveRegion: true,
      child: Text(text, key: key, style: TextStyle(color: color)),
    ),
  );

  /// What [card] states: the lines that differ with the button, then what is for reading only.
  Widget _card(BuildContext context, BusinessCard card) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final differences = differencesOf(widget.mine, card);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (differences.isNotEmpty) ...[
          Text(l10n.linkedDetailsDiffer, key: const ValueKey('linked-details-differ'), style: theme.textTheme.titleSmall),
          const FormGap.small(),
          _pair(
            Text(l10n.linkedDetailsYours, style: theme.textTheme.labelMedium),
            Text(l10n.linkedDetailsTheirs, style: theme.textTheme.labelMedium),
          ),
          for (final d in differences) _line(context, d),
          if (widget.onUse != null) ...[
            if (movesAddress(differences) && widget.region.isNotEmpty)
              Text(l10n.linkedDetailsRegion(widget.region), key: const ValueKey('linked-details-region')),
            const FormGap.small(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonal(
                key: const ValueKey('linked-details-use'),
                onPressed: _busy ? null : () => _use(differences),
                child: Text(l10n.linkedDetailsUse),
              ),
            ),
          ],
          const FormGap.small(),
        ],
        Text(
          '${l10n.linkedDetailsCurrency(card.currency)} · ${card.chargesVat ? l10n.linkedDetailsVat : l10n.linkedDetailsNoVat}',
          key: const ValueKey('linked-details-terms'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  /// One detail that differs: what it is, then the record's value and the business's.
  Widget _line(BuildContext context, DetailDifference d) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String shown(String value) => value.isEmpty
        ? l10n.billingCustomerUnstated
        : d.detail == LinkedDetail.country
        ? localizedCountryName(l10n, value)
        : value;
    return Padding(
      key: ValueKey('linked-details-line-${d.detail.name}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _label(l10n, d.detail),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            _pair(Text(shown(d.mine)), Text(shown(d.theirs))),
          ],
        ),
      ),
    );
  }

  /// Two cells of the same width beside each other.
  Widget _pair(Widget mine, Widget theirs) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: mine),
      const SizedBox(width: AppSpacing.md),
      Expanded(child: theirs),
    ],
  );
}

/// The name of [detail], as the record's own form names it.
String _label(AppLocalizations l10n, LinkedDetail detail) => switch (detail) {
  LinkedDetail.name => l10n.linkedDetailsName,
  LinkedDetail.street => l10n.billingCustomerStreet,
  LinkedDetail.postalCode => l10n.personalInfoPostalCode,
  LinkedDetail.city => l10n.billingCustomerCity,
  LinkedDetail.country => l10n.workspaceCountryLabel,
  LinkedDetail.vatId => l10n.billingCustomerVatId,
  LinkedDetail.legalId => l10n.billingCustomerLegalId,
};
