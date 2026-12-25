// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Bring data from a file" (Routes.takeOn), reached from the Master data page, the setup guide and the empty lists: what a
// person may bring from another system, an empty table for each of it, and the files the business brought so far with what became of them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/kit/bar_title.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_providers.dart';
import 'take_on_files_list.dart';
import 'take_on_kind_card.dart';

/// What a person may bring from a file, and the files brought so far.
class TakeOnScreen extends ConsumerWidget {
  /// The page of the open business.
  const TakeOnScreen({super.key, this.inSight});

  /// The part of the page's address that names [inSight], as `Routes.takeOnOf` writes it.
  static const kindQuery = 'kind';

  /// The kind whose card the page opens at, for whoever comes from its empty list; null opens it at the top.
  final TakeOnKind? inSight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final title = l10n.featureDataTakeOnTitle;
    final days = ref.watch(takeOnKeepDaysProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
    return Scaffold(
      appBar: titledPageBar(
        context,
        title: BarTitle(title, whenCut: l10n.takeOnTitleShort),
        actions: [HelpDot(title, anchor: MoneyHelpAnchor.moneyFromFile)],
      ),
      body: ListView(
        key: const ValueKey('take-on-page'),
        padding: AppSpacing.gutterAll,
        children: [
          Text(l10n.takeOnIntro),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.takeOnKept(days, appFormatOf(context).number(days))),
          const SizedBox(height: AppSpacing.lg),
          if (workspaceId != null) ...[
            _Kinds(kinds: ref.watch(takeOnKindsProvider), workspaceId: workspaceId, inSight: inSight),
            const SizedBox(height: AppSpacing.xl),
            TakeOnFilesList(workspaceId: workspaceId),
          ],
        ],
      ),
    );
  }
}

/// The cards of the kinds a person may bring: below each other, and two beside each other from an expanded window on.
class _Kinds extends StatelessWidget {
  const _Kinds({required this.kinds, required this.workspaceId, required this.inSight});

  final List<TakeOnKind> kinds;
  final String workspaceId;

  /// The kind whose card is brought into sight.
  final TakeOnKind? inSight;

  @override
  Widget build(BuildContext context) {
    final columns = WindowClass.of(context).atLeast(WindowClass.expanded) ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var first = 0; first < kinds.length; first += columns) ...[
          if (first > 0) const SizedBox(height: AppSpacing.md),
          // two cards beside each other are equally high, however long their sentences are
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = first; i < first + columns; i++) ...[
                  if (i > first) const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: i < kinds.length
                        ? _InSight(
                            on: kinds[i] == inSight,
                            child: TakeOnKindCard(
                              key: ValueKey('take-on-kind-${kinds[i].wire}'),
                              kind: kinds[i],
                              workspaceId: workspaceId,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Brings [child] to the top of the page when it is first drawn, if [on] and not all of it is in sight there already.
class _InSight extends StatefulWidget {
  const _InSight({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<_InSight> createState() => _InSightState();
}

/// Scrolls once, after the first frame: from then on the page is the person's.
class _InSightState extends State<_InSight> {
  @override
  void initState() {
    super.initState();
    if (widget.on) WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  /// Scrolls to the card unless the page as it opened shows it whole.
  void _show() {
    if (!mounted) return;
    final card = context.findRenderObject()!;
    final whole = RenderAbstractViewport.of(card).getOffsetToReveal(card, 1).offset;
    final page = Scrollable.of(context).position;
    if (whole > page.pixels) unawaited(Scrollable.ensureVisible(context));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
