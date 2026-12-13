// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3848 — what a widget can find out about the Demo, and its control bar.
//
// Apart from `demo_workspace.dart` on purpose: the screens of the live app
// ask "am I in the Demo" and the app's builder mounts the bar, so this file
// belongs to the first download, while the workspace that builds the
// session (with the fixture and its seed data) is a deferred library.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../i18n/app_format.dart';
import '../../i18n/format_controller.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../../time/clock.dart';
import '../../ui/adaptive/window_class.dart';
import '../demo_persona.dart';

/// What a widget inside the Demo environment can find out about it.
///
/// It is an [InheritedWidget] rather than a provider on purpose: the
/// session lives in the OUTER container, and a provider read from inside
/// the Demo container would be a second, unrelated copy whose reset did
/// nothing. Its absence is also the answer to "am I in Demo": live mode
/// has no ancestor to find.
class DemoEnvironment extends InheritedWidget {
  const DemoEnvironment({
    required this.persona,
    required this.onReset,
    required this.onViewAs,
    required this.onLeave,
    required super.child,
    this.returnsToWorkspace = false,
    super.key,
  });

  final DemoPersona persona;
  final VoidCallback onReset;
  final ValueChanged<DemoPersona> onViewAs;
  final VoidCallback onLeave;

  /// #3235 — the visit started from a signed-in person's workspace, and
  /// leaving takes them back to it.
  final bool returnsToWorkspace;

  /// The environment, or null in live mode.
  static DemoEnvironment? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DemoEnvironment>();

  @override
  bool updateShouldNotify(DemoEnvironment old) =>
      old.persona != persona || old.returnsToWorkspace != returnsToWorkspace;
}

/// The compact control every Demo screen carries: what this space is, who
/// the visitor is looking through, and how to leave or put it back.
///
/// It is one bar above the app rather than a banner each screen has to
/// remember, so the ordinary screens stay the ordinary screens. It is
/// mounted from the app's own `builder`, INSIDE the MaterialApp, because
/// a bar above it would have no theme and no translations. Being above the
/// Navigator it has no Overlay: a choice or a question unfolds in the bar
/// itself (#4832), never in a popup.
class DemoControls extends StatefulWidget {
  const DemoControls({required this.child, super.key});

  static const Key resetKey = Key('demo-reset');
  static const Key resetConfirmKey = Key('demo-reset-confirm');
  static const Key resetCancelKey = Key('demo-reset-cancel');
  static const Key viewAsKey = Key('demo-view-as');
  static const Key leaveKey = Key('demo-leave');

  /// #4832 -- the choice of [persona] in the unfolded viewpoints.
  static Key viewAsOption(DemoPersona persona) => Key('demo-view-as-${persona.name}');

  /// #4832 -- the viewpoints in the order the bar offers them, the kiosk tablet last.
  static const personas = [DemoPersona.owner, DemoPersona.admin, DemoPersona.member, DemoPersona.kiosk];

  final Widget child;

  /// The persona's own name, in the reader's language.
  static String personaLabel(AppLocalizations l10n, DemoPersona persona) {
    final words = l10n;
    return switch (persona) {
      DemoPersona.member => words.demoPersonaMember,
      DemoPersona.admin => words.demoPersonaAdmin,
      DemoPersona.kiosk => words.demoPersonaKiosk,
      DemoPersona.owner => words.demoPersonaOwner,
    };
  }

  /// Looks through [persona]. What was said to the previous one goes first
  /// (#3286): a message, or its action, of the old viewpoint never shows in
  /// the new one.
  static void viewAs(
    BuildContext context,
    DemoEnvironment env,
    DemoPersona persona,
  ) {
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    env.onViewAs(persona);
  }

  /// Puts the demo back as it started, and says so. The messages of the
  /// session that ends go first (#3286); the notice of the reset stays, and
  /// on a wide window it is no wider than it needs to be (#4832).
  static void resetWithNotice(BuildContext context, DemoEnvironment env) {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final wide = WindowClass.ofWidth(MediaQuery.sizeOf(context).width).atLeast(WindowClass.medium);
    messenger?.clearSnackBars();
    env.onReset();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.demoSessionResetDone),
        behavior: wide ? SnackBarBehavior.floating : null,
        width: wide ? 400 : null,
      ),
    );
  }

  @override
  State<DemoControls> createState() => _DemoControlsState();
}

/// What is unfolded in the bar: nothing, the viewpoints, or the reset question.
enum _Unfolded { none, viewpoints, reset }

class _DemoControlsState extends State<DemoControls> {
  _Unfolded _unfolded = _Unfolded.none;

  void _toggle(_Unfolded what) => setState(() => _unfolded = _unfolded == what ? _Unfolded.none : what);

  @override
  Widget build(BuildContext context) {
    final env = DemoEnvironment.maybeOf(context);
    if (env == null) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: scheme.secondaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(context, env),
                  if (_unfolded == _Unfolded.viewpoints) _viewpoints(context, env),
                  if (_unfolded == _Unfolded.reset) _resetQuestion(context, env),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }

  /// The one line: the day, the viewpoint, reset and leave. On a phone the
  /// two actions are icons, so the line stays one row (#4832).
  Widget _bar(BuildContext context, DemoEnvironment env) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final narrow = WindowClass.ofWidth(MediaQuery.sizeOf(context).width) == WindowClass.compact;
    final leave = env.returnsToWorkspace ? l10n.demoSessionReturn : l10n.demoSessionLeave;
    Widget action(Key key, IconData icon, String label, VoidCallback onPressed) => narrow
        // the bar sits above the Navigator: no Overlay for a tooltip, so the label is said by Semantics
        ? Semantics(
            label: label,
            button: true,
            excludeSemantics: true,
            child: TextButton(
              key: key,
              style: TextButton.styleFrom(
                minimumSize: const Size.square(kMinInteractiveDimension),
                padding: EdgeInsets.zero,
              ),
              onPressed: onPressed,
              child: Icon(icon),
            ),
          )
        : TextButton.icon(key: key, icon: Icon(icon), label: Text(label), onPressed: onPressed);
    final date = Semantics(
      label: l10n.demoSessionBadgeHint,
      // #3601 -- the demo lives on one fixed day: the bar says which. #4832 -- in the person's own format on
      // every page, so the one day has one spelling.
      child: Consumer(
        builder: (context, ref, _) => Text(
          l10n.demoSessionBadgeDate(
            ref.watch(personalFormatProvider).dates(DateShape.date).format(ref.watch(clockProvider).now()),
          ),
          key: const ValueKey('demo-bar-date'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSecondaryContainer),
        ),
      ),
    );
    final who = DemoControls.personaLabel(l10n, env.persona);
    // #4832 -- "View as" and the current viewpoint; a tap unfolds all four in the bar. On a phone the name alone,
    // with "View as" said to a screen reader.
    final viewAs = Semantics(
      label: narrow ? l10n.labelWithValue(l10n.demoSessionViewAs, who) : null,
      button: true,
      excludeSemantics: narrow,
      child: TextButton.icon(
        key: DemoControls.viewAsKey,
        icon: Icon(_unfolded == _Unfolded.viewpoints ? Icons.expand_less : Icons.expand_more, size: 18),
        label: Text(
          narrow ? who : l10n.labelWithValue(l10n.demoSessionViewAs, who),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onPressed: () => _toggle(_Unfolded.viewpoints),
      ),
    );
    final reset =
        action(DemoControls.resetKey, Icons.restart_alt, l10n.demoSessionReset, () => _toggle(_Unfolded.reset));
    final out = action(DemoControls.leaveKey, Icons.logout, leave, env.onLeave);
    if (narrow) {
      // One row on a phone (#4832): the date gives way, never the controls. At 320 with large text the viewpoint's
      // name alone outgrows what the two icons leave: it is held to that room and ellipsises, never overflowing.
      return Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, room) => Row(
                children: [
                  Expanded(child: date),
                  ConstrainedBox(constraints: BoxConstraints(maxWidth: room.maxWidth), child: viewAs),
                ],
              ),
            ),
          ),
          reset,
          out,
        ],
      );
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [date, viewAs, reset, out],
    );
  }

  /// #4832 -- every viewpoint, the current one marked.
  Widget _viewpoints(BuildContext context, DemoEnvironment env) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        for (final p in DemoControls.personas)
          ChoiceChip(
            key: DemoControls.viewAsOption(p),
            label: Text(DemoControls.personaLabel(l10n, p)),
            selected: p == env.persona,
            onSelected: (_) {
              setState(() => _unfolded = _Unfolded.none);
              if (p != env.persona) DemoControls.viewAs(context, env, p);
            },
          ),
      ],
    );
  }

  /// #4832 -- reset asks once: what the visitor did here is lost.
  Widget _resetQuestion(BuildContext context, DemoEnvironment env) {
    final l10n = context.l10n;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.demoSessionResetAsk, key: const ValueKey('demo-reset-question')),
        TextButton(
          key: DemoControls.resetCancelKey,
          onPressed: () => setState(() => _unfolded = _Unfolded.none),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: DemoControls.resetConfirmKey,
          onPressed: () {
            setState(() => _unfolded = _Unfolded.none);
            DemoControls.resetWithNotice(context, env);
          },
          child: Text(l10n.demoSessionReset),
        ),
      ],
    );
  }
}
