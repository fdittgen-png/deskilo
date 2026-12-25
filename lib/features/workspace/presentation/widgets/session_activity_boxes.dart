// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Kinds of activity" on the sheet of the kind of business: every kind on offer under the family it works like, and under a
// ticked kind the categories it can start with. What the business has already stands ticked and cannot be taken away here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/session_activity_choice.dart';
import '../../domain/session_variants.g.dart';
import '../../providers/session_activity_start.dart';
import '../business_kind_names.dart';
import '../session_variant_names.dart';

/// The name [box] has as a category, in the language of [l10n].
String activityBoxName(AppLocalizations l10n, ActivityBox box) => switch (box.starter) {
  null => sessionVariantName(l10n, box.variant) ?? box.variant,
  final starter => starterCategoryName(l10n, starter) ?? starter,
};

/// The kinds of activity of the business [workspaceId], for [choice]; nothing until the app hands the categories over.
class SessionActivityBoxes extends ConsumerWidget {
  const SessionActivityBoxes({
    super.key,
    required this.workspaceId,
    required this.choice,
    required this.kinds,
    required this.refresh,
  });

  final String workspaceId;
  final SessionActivityChoice choice;

  /// The kinds of business chosen above: their families come first and stand open.
  final Set<String> kinds;

  /// Draws the sheet again after a press.
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final start = ref.watch(sessionActivityStartProvider(workspaceId));
    if (start == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return FormSection(
      key: const ValueKey('business-activities'),
      title: l10n.businessActivitiesTitle,
      children: [
        Text(l10n.businessActivitiesHint),
        AsyncReadBody<List<StartedActivity>>.part(
          value: start.held.settledRead,
          onRetry: start.readAgain,
          data: (held) => _families(l10n, held),
        ),
      ],
    );
  }

  /// The families, those of the business first, each with its kinds. The general row of a family is the kind of the business
  /// itself and is not offered.
  Widget _families(AppLocalizations l10n, List<StartedActivity> held) {
    final byFamily = <String, List<String>>{};
    for (final v in sessionVariantChoices(l10n)) {
      if (v.code != v.family) byFamily.putIfAbsent(v.family, () => []).add(v.code);
    }
    final order = [...byFamily.keys.where(kinds.contains), ...byFamily.keys.where((f) => !kinds.contains(f))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final family in order)
          // another kind of business opens another family, so whether it is the business's is part of the key
          KeyedSubtree(
            key: ValueKey('$family-${kinds.contains(family)}'),
            child: ExpansionTile(
              key: ValueKey('business-activity-family-$family'),
              title: Text(businessKindLabel(l10n, family) ?? family),
              initiallyExpanded: kinds.contains(family),
              maintainState: true,
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              children: [for (final code in byFamily[family]!) ..._boxesOf(l10n, code, held)],
            ),
          ),
      ],
    );
  }

  /// The box of the kind [code] and, while it is ticked or there, those of its starter categories.
  List<Widget> _boxesOf(AppLocalizations l10n, String code, List<StartedActivity> held) {
    final kind = (variant: code, starter: null);
    final there = choice.isMade(kind) || held.any((h) => h.variant == code);
    return [
      _ActivityBoxTile(box: kind, there: there, choice: choice, refresh: refresh),
      if (there || choice.isTicked(kind))
        for (final starter in sessionVariants[code]!.starterCategories)
          if ((variant: code, starter: starter) case final box)
            _ActivityBoxTile(
              box: box,
              there: choice.isMade(box) || held.any((h) => h.variant == code && _sameName(h.name, activityBoxName(l10n, box))),
              choice: choice,
              refresh: refresh,
            ),
    ];
  }

  /// Whether two names are one to the business: capitals and spaces around a name do not make another.
  static bool _sameName(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();
}

/// One box, with what is known of it under its name: that it is there already, or why it was not saved.
class _ActivityBoxTile extends StatelessWidget {
  const _ActivityBoxTile({required this.box, required this.there, required this.choice, required this.refresh});

  final ActivityBox box;

  /// The business has it: it stands ticked and cannot be pressed.
  final bool there;
  final SessionActivityChoice choice;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final refusal = there ? null : choice.refusalOf(box);
    final key = 'business-activity-${box.variant}${box.starter == null ? '' : '-${box.starter}'}';
    final row = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCheckbox(
          key: ValueKey(key),
          title: activityBoxName(l10n, box),
          value: there || choice.isTicked(box),
          onChanged: there
              ? null
              : (_) {
                  choice.toggle(box);
                  refresh();
                },
        ),
        if (there)
          Text(l10n.businessActivityThere, key: ValueKey('$key-there'), style: Theme.of(context).textTheme.bodySmall)
        else if (refusal != null)
          FieldProblem(key: ValueKey('$key-refused'), text: refusal),
      ],
    );
    return box.starter == null ? row : Padding(padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg), child: row);
  }
}
