// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1379 — what a visitor is told before they walk in.
//
// The sheet exists because the answer to "is this real?" has to be given
// BEFORE somebody starts clicking, not inferred afterwards from a badge.
// It says three things plainly: the data is invented, nothing reaches a
// real workspace or leaves the device, and no account is needed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/demo_visit.dart';
import '../../../features/auth/providers/auth_providers.dart';
import '../../../features/kiosk/providers/kiosk_mode.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../../trace/trace_logger.dart';
import '../../ui/app_sheet.dart';
import '../../ui/loading_view.dart';
import '../demo_entry.dart';
import '../demo_link.dart';
import '../demo_loader.dart';
import '../demo_reload_marker_provider.dart';
import 'demo_examples_list.dart';

/// The button that offers the demonstration space.
class DemoEntryButton extends ConsumerWidget {
  const DemoEntryButton({super.key});

  static const Key buttonKey = Key('demo-entry');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The flag gates the offer (HARD RULE #502). At the sign-in screen no
    // workspace is chosen yet, so this resolves to the registry default;
    // inside a space it is that space's answer.
    if (!ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.demoMode)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return TextButton.icon(
      key: buttonKey,
      icon: const Icon(Icons.play_circle_outline),
      label: Text(l10n.demoEntryAction),
      onPressed: () => _showDemoEntrySheet(context, ref, null, null),
    );
  }
}

/// #2400 — opens the explanation without the tap, for a link that asked
/// for the demo (`/demo`, `/auth?demo=1`) or a setup example; only where the
/// button would be offered. [beforeEnter] runs once the visitor agreed and
/// the visit is about to start, so a screen keeps its unsubmitted choices
/// only for a visit that really begins (#3235). Answers whether it did.
Future<bool> offerDemoEntry(
  BuildContext context,
  WidgetRef ref, {
  DemoLink? link,
  VoidCallback? beforeEnter,
  bool explained = false,
}) async {
  if (!ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.demoMode)) {
    return false;
  }
  return _showDemoEntrySheet(context, ref, link, beforeEnter, explained: explained);
}

/// Explains the demonstration space, and enters it if the visitor agrees.
///
/// A signed-in person keeps their login: the visit records who they are
/// and where they were ([DemoVisit]), and the sheet says so. The identity
/// is read again after the sheet, so a late "start" after the account or
/// the workspace changed captures nothing and enters nothing.
Future<bool> _showDemoEntrySheet(
  BuildContext context,
  WidgetRef ref,
  DemoLink? link,
  VoidCallback? beforeEnter, {
  bool explained = false,
}) async {
  // Already inside the demo, or a visit is open or being opened (#5218): no
  // second one, and the first return target stands.
  if (_opening || ref.read(demoEntryProvider)) return false;
  final visit = ref.read(demoVisitProvider.notifier);
  final before = await _identityOrNull(visit);
  if (!context.mounted) return false;
  final route = before == null ? null : visit.currentRoute();
  // #4795 slice 9 (#4824) -- a page that already explains the Demo (the entry page) enters at once; elsewhere the
  // sheet explains it and asks. Consent is asked either way. #4952 -- the sheet may answer with an example's link.
  final chosen = explained ? const DemoLink() : await _explain(context, signedOut: before == null);
  if (chosen == null || !context.mounted) return false;
  final target = chosen.isEmpty ? link : chosen;
  if (_opening || ref.read(demoEntryProvider)) return false;
  _opening = true;
  // #5218 -- from the choice until the Demo shows, the page says it is
  // opening it, and nothing behind it can be used.
  final preparing = _Preparing.show(context);
  try {
    if (!await _Consent.holds(context, ref, visit, before)) return false;
    if (!context.mounted) return false;
    if (before != null &&
        !visit.begin(DemoOrigin(identity: before, route: route))) {
      return false;
    }
    try {
      // The fixture is built here, before anything is committed: a demo
      // that cannot start leaves the real workspace exactly as it was.
      // #3848 — the Demo's library is fetched first; a failed fetch is a
      // Demo that cannot start. #2872 — the link's viewpoint is taken now, its
      // space and screen once the demo scope exists (DemoWorkspace applies them).
      await startDemoSession(ref, target?.persona);
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'demo', 'demo_entry_sheet: Object handled', error: e, stackTrace: st);
      visit.cancel();
      // #5218 -- trying again opens the example chosen, not the sheet
      if (context.mounted) {
        _Failure.say(
          context,
          ref,
          e,
          retry: () => _showDemoEntrySheet(context, ref, target, beforeEnter, explained: true),
        );
      }
      return false;
    }
    if (!context.mounted) {
      visit.cancel();
      return false;
    }
    // #3235 — a later reload of this tab must reopen the Demo entry, never the
    // live screen behind it. If the tab cannot hold that hint, the visit fails
    // closed instead of starting unprotected.
    if (!_Failure.markerArmed(context, ref)) {
      visit.cancel();
      return false;
    }
    beforeEnter?.call();
    if (target != null) ref.read(pendingDemoLinkProvider.notifier).hold(target);
    ref.read(demoEntryProvider.notifier).enter();
    return true;
  } finally {
    _opening = false;
    preparing.remove();
  }
}

/// What a start that failed says, and the reload hint it needs first.
abstract final class _Failure {
  /// Says the Demo could not open: a build published since this page opened
  /// is reloaded whole (#4831); anything else is tried again by [retry].
  static void say(BuildContext context, WidgetRef ref, Object error, {required Future<bool> Function() retry}) {
    final l10n = context.l10n;
    final reload = demoNeedsReload(ref, error);
    final page = ref.read(demoPageProvider);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(reload ? l10n.demoNewVersion : l10n.demoEntryFailed),
        action: reload
            ? SnackBarAction(
                key: const ValueKey('demo-entry-reload'),
                label: l10n.demoReloadPage,
                onPressed: page.reload,
              )
            : SnackBarAction(
                key: const ValueKey('demo-entry-retry'),
                label: l10n.commonRetry,
                onPressed: () {
                  if (context.mounted) unawaited(retry());
                },
              ),
      ),
    );
  }

  /// #3235 — a later reload of this tab must reopen the Demo entry, never the
  /// live screen behind it. If the tab cannot hold that hint, the visit fails
  /// closed instead of starting unprotected (and says so).
  static bool markerArmed(BuildContext context, WidgetRef ref) {
    final marker = ref.read(demoReloadMarkerProvider);
    if (marker == null || marker.arm()) return true;
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.l10n.demoEntryFailed)));
    }
    return false;
  }
}

/// #5218 -- whether a Demo is being opened: a second start meanwhile does
/// nothing (a double tap, the page's start and a link's).
bool _opening = false;

/// #5218 -- the status shown while a Demo is being opened.
@visibleForTesting
const Key demoPreparingKey = Key('demo-entry-preparing');

/// #5218 -- what the page shows while a Demo is being opened: a barrier no
/// tap goes through, and a said status (no motion when the device asks for
/// none). Above everything, so the screen it was started from is not used.
final class _Preparing {
  _Preparing._(this._entry);

  final OverlayEntry? _entry;
  bool _removed = false;

  static _Preparing show(BuildContext context) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return _Preparing._(null);
    final text = context.l10n.demoEntryPreparing;
    final entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          const ModalBarrier(dismissible: false, color: Colors.black26),
          Center(
            child: Card(
              key: demoPreparingKey,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (MediaQuery.disableAnimationsOf(context))
                        const Icon(Icons.hourglass_top)
                      else
                        const SizedBox.square(dimension: 40, child: LoadingView()),
                      const SizedBox(width: AppSpacing.lg),
                      Flexible(child: Text(text)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(entry);
    return _Preparing._(entry);
  }

  void remove() {
    final entry = _entry;
    if (entry == null || _removed) return;
    _removed = true;
    entry
      ..remove()
      ..dispose();
  }
}

/// The sheet that explains the Demo and asks to start it: an empty link for the plain start, an example's link
/// (#4952), or null when the visitor leaves.
Future<DemoLink?> _explain(BuildContext context, {required bool signedOut}) {
  final l10n = context.l10n;
  return showAppSheet<DemoLink>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // #4952 -- the examples make the sheet taller than a small window: it scrolls, its start action first
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.demoEntryTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              signedOut ? l10n.demoEntryBody : l10n.demoEntryBodySignedIn,
            ),
            const SizedBox(height: AppSpacing.xl),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                key: const Key('demo-entry-start'),
                onPressed: () => Navigator.of(context).pop(const DemoLink()),
                child: Text(l10n.demoEntryStart),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            DemoExamplesList(onPick: (link) => Navigator.of(context).pop(link)),
          ],
        ),
      ),
      ),
    ),
  );
}

/// #3235 — the checks that must still pass after consent.
abstract final class _Consent {
  /// #3235 — after consent: a signed-in person's workspace may have changed
  /// while the sheet was open (the Demo flag switched off, the kiosk locked),
  /// so both are read again, resolved; the public Demo of a visitor who is not
  /// signed in is not asked. The identity is read after them, last before the
  /// visit begins, and the account and workspace standing then must still be
  /// the ones consented (the identity read itself awaits).
  static Future<bool> holds(
    BuildContext context,
    WidgetRef ref,
    DemoVisit visit,
    DemoIdentity? before,
  ) async {
    if (before != null && !await _signedInMayStillEnter(ref)) return false;
    if (!context.mounted) return false;
    if (await _identityOrNull(visit) != before) return false;
    if (!context.mounted || before == null) return true;
    return ref.read(authStateProvider).value == before.userId &&
        ref.read(activeWorkspaceIdProvider).value == before.workspaceId;
  }

  /// Whether the signed-in workspace still allows a Demo visit: the Demo flag
  /// on, and no locked kiosk. Unresolved or failing reads refuse.
  static Future<bool> _signedInMayStillEnter(WidgetRef ref) async {
    try {
      final features = await ref.read(enabledFeaturesProvider.future);
      final member = await ref.read(myMemberProvider.future);
      if (!features.contains(WorkspaceFeature.demoMode)) return false;
      return member?.isKiosk != true ||
          !features.contains(WorkspaceFeature.kioskMode) ||
          ref.read(kioskModeProvider) == KioskModeDecision.rejected;
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'demo', 'demo_entry_sheet: Object handled', error: e, stackTrace: st);
      return false;
    }
  }
}

/// Who is signed in; null when nobody is, or the session cannot be read —
/// then the visit is the public one and nothing is captured.
Future<DemoIdentity?> _identityOrNull(DemoVisit visit) async {
  try {
    return await visit.identity();
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.info, 'demo', 'demo_entry_sheet: Object handled', error: e, stackTrace: st);
    return null;
  }
}
