// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One business that knows the person, in Me's peek: every capacity with its days and the act that ends it where the
// person may, the parts of the profile that reach the business, and the parts whose chosen places name it. After an act
// the detail follows the new read of the list.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/scoped_messenger.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/business_capacities.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/visibility.dart';
import '../providers/business_capacities_provider.dart';
import '../providers/me_providers.dart';
import 'business_capacity_words.dart';
import 'ending_acts.dart';
import 'visibility_labels.dart';

/// The detail of [business], closed by its own button, Esc or a tap beside it.
class KnownBusinessPeek extends StatelessWidget {
  const KnownBusinessPeek({super.key, required this.business});

  /// The business as the list showed it when the detail opened.
  final KnowingBusiness business;

  /// Draws the name over the body. The peek has a messenger of its own: what an act answers is said in the peek, where
  /// the page's own notice would lie under it.
  @override
  Widget build(BuildContext context) => ScopedMessenger(
    child: Scaffold(
      key: const ValueKey('known-business-peek'),
      backgroundColor: MeTokens.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(MeSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      business.name ?? context.l10n.meRefUnnamed,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('known-business-peek-close'),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              _PeekBody(id: business.workspaceId),
            ],
          ),
        ),
      ),
    ),
  );
}

/// What the present read of the list says of the business [id].
class _PeekBody extends ConsumerWidget {
  const _PeekBody({required this.id});

  final String id;

  /// Draws the capacities, the parts and the chosen places, or why the list could not be read.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final read = ref.watch(businessCapacitiesProvider);
    final business = switch (read.settledRead) {
      AsyncData(:final value) => value.where((b) => b.workspaceId == id).firstOrNull,
      _ => null,
    };
    if (read.settledRead case AsyncError(:final error)) {
      return ReadFailureBanner(
        key: const ValueKey('known-business-unavailable'),
        error: error,
        onRetry: () => ref.invalidate(businessCapacitiesProvider),
      );
    }
    if (!read.hasValue) return const LoadingView();
    final plain = text.bodyMedium?.copyWith(color: t.secondaryText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (business?.testSide ?? false) Text(l10n.meTestBusiness, style: plain),
        _heading(context, l10n.meKnownAs),
        if (business == null)
          Text(l10n.meKnownNoCapacity, style: plain)
        else
          // An act waits for the read after the last one: a button never acts on what the list said before.
          _Capacities(business: business, current: read.isCurrent),
        _heading(context, l10n.meKnownParts),
        if (business?.parts.isEmpty ?? true) Text(l10n.meKnownNoParts, style: plain),
        for (final part in business?.parts ?? const <VisibilityField?>[])
          if (part == null)
            _line(context, Icons.help_outline, l10n.meKnownOtherPart)
          else
            _line(context, visibilityFieldIcon(part), visibilityFieldLabel(l10n, part)),
        if (business != null) _ChosenFor(business: business),
        const SizedBox(height: MeSpace.s5),
        Text(l10n.meKnownEndsHere, key: const ValueKey('known-business-ends-here'), style: plain),
        const SizedBox(height: MeSpace.s2),
        Text(l10n.meKnownKeeps, key: const ValueKey('known-business-keeps'), style: plain),
      ],
    );
  }
}

/// A heading of the detail.
Widget _heading(BuildContext context, String words) => Padding(
  padding: const EdgeInsets.only(top: MeSpace.s5, bottom: MeSpace.s2),
  child: Text(
    words,
    style: Theme.of(context).textTheme.titleSmall?.copyWith(color: MeTokens.of(context).text),
  ),
);

/// One line of the detail: its glyph, its words, what is said under them, and its act below.
Widget _line(BuildContext context, IconData icon, String words, {List<String> notes = const [], Widget? act}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: MeTokens.of(context).secondaryText),
          title: Text(words),
          subtitle: notes.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final note in notes) Text(note)],
                ),
        ),
        ?act,
      ],
    );

/// The capacities of [business], each with its act or with who ends it.
class _Capacities extends ConsumerWidget {
  const _Capacities({required this.business, required this.current});

  final KnowingBusiness business;

  /// Whether the list on screen is the server's present answer.
  final bool current;

  /// Draws one line per capacity.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    // An owner hands the business over first. While that is not known the act is offered: the server keeps the last owner.
    final isOwner = switch (ref.watch(myMembershipsProvider).settled) {
      final mine? => mine.any((m) => m.workspaceId == business.workspaceId && m.isOwner),
      null => false,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in business.capacities)
          _line(
            context,
            _icon(c.kind),
            businessCapacityWord(l10n, c.kind),
            notes: [businessCapacityDays(l10n, format, c), ?_whoEnds(l10n, c, isOwner: isOwner)],
            act: _actOf(c, isOwner: isOwner),
          ),
      ],
    );
  }

  /// The act that ends [c], or null where the person has none.
  Widget? _actOf(BusinessCapacity c, {required bool isOwner}) => switch (c.kind) {
    _ when c.state == BusinessCapacityState.ended => null,
    BusinessCapacityKind.member when !isOwner => _LeaveAct(business: business, current: current),
    BusinessCapacityKind.billing => _EndBillingAct(business: business, capacity: c, current: current),
    _ => null,
  };

  /// Who ends [c] where the person cannot, or null.
  static String? _whoEnds(AppLocalizations l10n, BusinessCapacity c, {required bool isOwner}) => switch (c.kind) {
    _ when c.state == BusinessCapacityState.ended => null,
    BusinessCapacityKind.member when isOwner => l10n.meLeaveOwner,
    BusinessCapacityKind.practitioner => l10n.meKnownEngagementEnds,
    BusinessCapacityKind.request => l10n.meKnownRequestWaits,
    _ => null,
  };

  /// The glyph of a capacity.
  static IconData _icon(BusinessCapacityKind kind) => switch (kind) {
    BusinessCapacityKind.member => Icons.badge_outlined,
    BusinessCapacityKind.request => Icons.hourglass_empty,
    BusinessCapacityKind.practitioner => Icons.self_improvement,
    BusinessCapacityKind.billing => Icons.receipt_long_outlined,
    BusinessCapacityKind.guest => Icons.confirmation_number_outlined,
    BusinessCapacityKind.unknown => Icons.help_outline,
  };
}

/// The button that leaves the membership of [business].
class _LeaveAct extends ConsumerWidget {
  const _LeaveAct({required this.business, required this.current});

  final KnowingBusiness business;
  final bool current;

  /// Draws the button, at rest while the list is read again.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return TextButton(
      key: const ValueKey('known-business-leave'),
      onPressed: current
          ? () => unawaited(
              EndingActs(ref).leave(context,
                id: business.workspaceId,
                name: business.name ?? l10n.meRefUnnamed,
                isOwner: false,
                mayTeach: business.capacities.any(
                  (c) => c.kind == BusinessCapacityKind.practitioner && c.state != BusinessCapacityState.ended,
                ),
              ),
            )
          : null,
      child: Text(l10n.meLeaveAction),
    );
  }
}

/// The button that gives back the access to invoices [capacity] stands for, or why that access could not be read.
class _EndBillingAct extends ConsumerWidget {
  const _EndBillingAct({required this.business, required this.capacity, required this.current});

  final KnowingBusiness business;
  final BusinessCapacity capacity;
  final bool current;

  /// Draws the button, at rest until the access it ends is known.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refs = ref.watch(personalWorkspaceRefsProvider);
    if (refs.settledRead case AsyncError(:final error)) {
      return ReadFailureBanner(
        key: const ValueKey('known-business-accesses-unavailable'),
        error: error,
        onRetry: () => ref.invalidate(personalWorkspaceRefsProvider),
      );
    }
    final standing = [
      for (final c in business.capacities)
        if (c.kind == BusinessCapacityKind.billing && c.state != BusinessCapacityState.ended) c,
    ];
    final grants = [
      for (final g in refs.settled?.billingSources ?? const <BillingAccessSource>[])
        if (g.workspaceId == business.workspaceId) g,
    ];
    final index = standing.indexOf(capacity);
    // Both lists come in the order the accesses were accepted. While they do not match, one of them is older than the
    // other: no access is ended by guess.
    final grant = grants.length == standing.length ? grants[index] : null;
    return TextButton(
      key: ValueKey('known-business-end-billing-$index'),
      onPressed: current && refs.isCurrent && grant != null
          ? () => unawaited(EndingActs(ref).endBilling(context, business: business, grant: grant))
          : null,
      child: Text(context.l10n.meEndBillingAction),
    );
  }
}

/// The parts of the profile whose chosen places name [business], each with the way out; nothing where there is none.
class _ChosenFor extends ConsumerWidget {
  const _ChosenFor({required this.business});

  final KnowingBusiness business;

  /// Draws one line per part, or why the choices could not be read.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(myVisibilityProvider);
    if (read.settledRead case AsyncError(:final error)) {
      return ReadFailureBanner(
        key: const ValueKey('known-business-choices-unavailable'),
        error: error,
        onRetry: () => ref.invalidate(myVisibilityProvider),
      );
    }
    final visibility = read.settled;
    if (visibility == null) return const SizedBox.shrink();
    // A chosen place is saved as "<installation>:<business>"; this list names only businesses of my personal home, so
    // the local id decides.
    String? chosenId(FieldAudience choice) => choice.workspaces
        .where((place) => place.split(':').last == business.workspaceId && isChosenFor(choice, place))
        .firstOrNull;
    final chosen = [
      for (final field in VisibilityField.values)
        if (chosenId(visibility.of(field)) case final place?) (field, place),
    ];
    if (chosen.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, l10n.meKnownChosenFor),
        for (final (field, place) in chosen)
          _line(
            context,
            visibilityFieldIcon(field),
            visibilityFieldLabel(l10n, field),
            act: TextButton(
              key: ValueKey('known-business-take-out-${field.wire}'),
              onPressed: read.isCurrent
                  ? () => unawaited(
                      EndingActs(ref).takeOut(context,
                        business: business,
                        networkId: place,
                        field: field,
                        visibility: visibility,
                      ),
                    )
                  : null,
              child: Text(l10n.meTakeOutAction),
            ),
          ),
      ],
    );
  }
}
