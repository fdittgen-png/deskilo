// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page finds out about a visit to the made-up businesses, and the slim line above every page of one. The line says that this is
// an example to look at, which day it stands on, in which business and with whose eyes the visitor is, and how to leave. It is mounted
// from the app's own `builder`, above the Navigator: a choice unfolds in the line itself, never in a popup.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../i18n/app_format.dart';
import '../i18n/format_controller.dart';
import '../l10n/context_l10n.dart';
import '../theme/app_spacing.dart';
import '../time/clock.dart';
import '../trace/refusal_text.dart';
import '../trace/trace_logger.dart';
import '../ui/adaptive/window_class.dart';
import '../ui/app_snack.dart';
import 'data/look_scenario.dart';
import 'data/look_visit.dart';

/// The visit a page is shown in. Its absence is the answer everywhere else: the app is the person's own.
class LookEnvironment extends InheritedWidget {
  const LookEnvironment({
    required this.visit,
    required this.onLook,
    required this.onAgain,
    required this.onLeave,
    required super.child,
    super.key,
  });

  final LookVisit visit;

  /// Goes on at another business, or with another sight.
  final void Function({LookBusiness? business, LookSight? sight}) onLook;

  /// Begins again where the visit ended.
  final Future<void> Function() onAgain;
  final VoidCallback onLeave;

  /// The visit, or null where the app is the person's own.
  static LookEnvironment? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LookEnvironment>();

  @override
  bool updateShouldNotify(LookEnvironment old) => old.visit != visit;
}

/// What the sight is called.
String _sightWords(AppLocalizations l10n, LookSight sight) => switch (sight) {
  LookSight.owner => l10n.lookSightOwner,
  LookSight.member => l10n.lookSightMember,
};

/// The line above every page of a visit; [child] alone where there is none.
class LookControls extends StatefulWidget {
  const LookControls({required this.child, super.key});

  static const choiceKey = Key('look-choice');
  static const leaveKey = Key('look-leave');
  static const againKey = Key('look-again');
  static Key sightKey(LookSight sight) => Key('look-sight-${sight.name}');
  static Key businessKey(String id) => Key('look-business-$id');

  final Widget child;

  @override
  State<LookControls> createState() => _LookControlsState();
}

class _LookControlsState extends State<LookControls> {
  bool _unfolded = false;

  /// Another visit begins where this one ended.
  bool _beginning = false;

  /// Why it did not.
  String? _refused;

  void _look(LookEnvironment env, {LookBusiness? business, LookSight? sight}) {
    setState(() => _unfolded = false);
    AppSnack.clear(context); // what was said in the business before belongs to it
    env.onLook(business: business, sight: sight);
  }

  Future<void> _again(LookEnvironment env, AppLocalizations l10n) async {
    setState(() {
      _beginning = true;
      _refused = null;
    });
    String? refused;
    try {
      await env.onAgain();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('look', 'another visit did not begin', error: e, stackTrace: st);
      refused = knownRefusalText(l10n, e) ?? l10n.lookEnterFailed;
    }
    if (!mounted) return;
    setState(() {
      _beginning = false;
      _refused = refused;
    });
  }

  @override
  Widget build(BuildContext context) {
    final env = LookEnvironment.maybeOf(context);
    if (env == null) return widget.child;
    final theme = Theme.of(context);
    return Theme(
      data: _quietButtons(theme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: theme.colorScheme.surfaceContainerHighest,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (env.visit.ended case final why?) _ended(context, env, why) else _line(context, env),
                    if (_unfolded && env.visit.ended == null) _choices(context, env),
                  ],
                ),
              ),
            ),
          ),
          // a page silences what was drawn before it, for who hears the screen: in a container of its own it leaves the line alone
          Expanded(child: Semantics(container: true, child: widget.child)),
        ],
      ),
    );
  }

  /// The one line while the visit goes on. On a phone the date gives way and leaving is a sign, so that it stays one row.
  Widget _line(BuildContext context, LookEnvironment env) {
    final l10n = context.l10n;
    final narrow = WindowClass.ofWidth(MediaQuery.sizeOf(context).width) == WindowClass.compact;
    final where = l10n.lookWhere(env.visit.business.name, _sightWords(l10n, env.visit.sight));
    final what = Semantics(
      label: l10n.lookBarHint,
      child: Consumer(
        builder: (context, ref, _) => Text(
          narrow
              ? l10n.lookBar
              : l10n.lookBarOn(
                  ref.watch(personalFormatProvider).dates(DateShape.date).format(ref.watch(clockProvider).now()),
                ),
          key: const ValueKey('look-bar'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ),
    );
    final choice = TextButton.icon(
      key: LookControls.choiceKey,
      icon: Icon(_unfolded ? Icons.expand_less : Icons.expand_more, size: 18),
      label: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: () => setState(() => _unfolded = !_unfolded),
    );
    if (!narrow) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          what,
          choice,
          TextButton.icon(key: LookControls.leaveKey, icon: const Icon(Icons.logout), label: Text(l10n.lookLeave), onPressed: env.onLeave),
        ],
      );
    }
    return Row(
      children: [
        Flexible(child: what),
        Flexible(child: choice),
        TextButton(
          key: LookControls.leaveKey,
          style: TextButton.styleFrom(minimumSize: const Size.square(kMinInteractiveDimension), padding: EdgeInsets.zero),
          onPressed: env.onLeave,
          // above the Navigator there is no Overlay for a tooltip, so the icon says the word itself
          child: Icon(Icons.logout, semanticLabel: l10n.lookLeave),
        ),
      ],
    );
  }

  /// Whose eyes and which business, unfolded; with many businesses it scrolls within half the window.
  Widget _choices(BuildContext context, LookEnvironment env) {
    final l10n = context.l10n;
    final visit = env.visit;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final sight in visit.business.sights.keys)
                  ChoiceChip(
                    key: LookControls.sightKey(sight),
                    label: Text(_sightWords(l10n, sight)),
                    selected: sight == visit.sight,
                    onSelected: (_) => _look(env, sight: sight),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final business in visit.scenario.businesses)
                  ChoiceChip(
                    key: LookControls.businessKey(business.id),
                    label: Text(business.name, softWrap: true, maxLines: 3),
                    selected: business.id == visit.business.id,
                    onSelected: (_) => _look(env, business: business),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _ended(BuildContext context, LookEnvironment env, LookEnd why) {
    final l10n = context.l10n;
    return Semantics(
      liveRegion: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(switch (why) {
            LookEnd.over => l10n.lookEndedOver,
            LookEnd.closed => l10n.lookEndedClosed,
          }, key: const ValueKey('look-ended')),
          if (_refused case final refused?) Text(refused, key: const ValueKey('look-again-refused')),
          if (why == LookEnd.over)
            TextButton(
              key: LookControls.againKey,
              onPressed: _beginning ? null : () => unawaited(_again(env, l10n)),
              child: Text(l10n.lookAgain),
            ),
          TextButton(key: LookControls.leaveKey, onPressed: env.onLeave, child: Text(l10n.lookLeave)),
        ],
      ),
    );
  }
}

/// The app's own look with its main actions quiet: they are there to be seen, and change nothing.
ThemeData _quietButtons(ThemeData theme) {
  final scheme = theme.colorScheme;
  final quiet = ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHighest),
    foregroundColor: WidgetStatePropertyAll(scheme.onSurfaceVariant),
    elevation: const WidgetStatePropertyAll(0),
  );
  return theme.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: quiet.merge(theme.filledButtonTheme.style)),
    floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
      backgroundColor: scheme.surfaceContainerHighest,
      foregroundColor: scheme.onSurfaceVariant,
      elevation: 0,
    ),
  );
}

/// The reason above the last button of a form, in a visit; nothing anywhere else.
class LookOnlyNote extends StatelessWidget {
  const LookOnlyNote({this.shown = true, super.key});

  /// Whether this is the step whose button would save.
  final bool shown;

  @override
  Widget build(BuildContext context) => !shown || LookEnvironment.maybeOf(context) == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            context.l10n.lookNothingKept,
            key: const ValueKey('look-nothing-kept'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
}
