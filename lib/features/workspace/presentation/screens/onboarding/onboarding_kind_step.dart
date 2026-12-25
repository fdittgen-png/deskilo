// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "What do you do?" The kinds of business, nothing chosen; a shop's type under its own line; the further kinds closed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/ui/form_kit.dart';
import '../../../../../core/ui/inline_banner.dart';
import '../../../../../core/ui/loading_view.dart';
import '../../../domain/business_kind.dart';
import '../../../domain/business_start_draft.dart';
import '../../../domain/known_business_kind.dart';
import '../../widgets/business_kind_group.dart';

/// Shows [builder] with the kinds the server has, once they are read; a failure says so and offers to read them again.
class OnboardingKinds extends StatelessWidget {
  const OnboardingKinds({required this.kinds, required this.onRetry, required this.builder, super.key});

  final AsyncValue<List<BusinessKind>> kinds;
  final VoidCallback onRetry;
  final Widget Function(List<BusinessKind> kinds) builder;

  @override
  Widget build(BuildContext context) => switch (kinds) {
    AsyncValue(:final value?) => builder(value),
    AsyncValue(hasError: true) => InlineBanner(
      key: const ValueKey('onboarding-kinds-failed'),
      icon: Icons.cloud_off_outlined,
      text: context.l10n.onboardingKindsUnread,
      actionLabel: context.l10n.commonRetry,
      onAction: onRetry,
    ),
    _ => const LoadingView(),
  };
}

/// The screen of the kinds.
class OnboardingKindStep extends StatelessWidget {
  const OnboardingKindStep({
    required this.kinds,
    required this.draft,
    required this.onDraft,
    required this.missing,
    super.key,
  });

  /// The kinds the server has, in its order.
  final List<BusinessKind> kinds;
  final BusinessStartDraft draft;
  final ValueChanged<BusinessStartDraft> onDraft;

  /// Whether "Next" was pressed without a choice.
  final bool missing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final known = [for (final k in kinds) ?KnownBusinessKind.fromCode(k.code)];
    final shopType = Column(
      children: [
        const FormGap.small(),
        // recorder-key-exempt: a section, not a control; its field carries the key
        ShopTypeField(type: draft.shopType, onChanged: (type) => onDraft(draft.withShopType(type))),
        const FormGap.small(),
      ],
    );
    return Column(
      key: const ValueKey('onboarding-kind'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (missing)
          Semantics(
            liveRegion: true,
            child: InlineBanner(
              key: const ValueKey('onboarding-kind-missing'),
              icon: Icons.error_outline,
              text: l10n.onboardingKindMissing,
            ),
          ),
        BusinessKindGroup(
          codes: [for (final k in known) k.code],
          chosen: draft.kind?.code,
          autofocus: true,
          onChosen: (code) {
            if (KnownBusinessKind.fromCode(code) case final kind?) onDraft(draft.withKind(kind));
          },
          underChosen: draft.kind?.asksShopType ?? false ? shopType : null,
        ),
        // a further kind goes with a first one
        if (draft.kind != null)
          ExpansionTile(
            key: const ValueKey('onboarding-more-kinds'),
            tilePadding: EdgeInsets.zero,
            title: Text(l10n.onboardingMoreKinds),
            subtitle: draft.moreKinds.isEmpty
                ? null
                : Text([for (final k in draft.moreKinds) businessKindNameOrCode(l10n, k.code)].join(', ')),
            children: [
              for (final k in known)
                if (k != draft.kind) ...[
                  CheckboxListTile(
                    key: ValueKey('business-kind-more-${k.code}'),
                    value: draft.moreKinds.contains(k),
                    contentPadding: EdgeInsets.zero,
                    title: Text(businessKindNameOrCode(l10n, k.code)),
                    onChanged: (_) => onDraft(draft.withMoreKind(k)),
                  ),
                  if (k.asksShopType && draft.moreKinds.contains(k)) shopType,
                ],
            ],
          ),
        const FormGap.small(),
      ],
    );
  }
}
