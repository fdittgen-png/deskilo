// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- the person's own choice of what their Me space shows: a switch per function they may hide. A hidden function
// leaves their Me menu and pages, on every device they use; switching it back shows it again with nothing lost. Home,
// their spaces, My data and Me itself are always there and are not listed. Meetings and the calendar's export live in
// the calendar: while the calendar is hidden, they are hidden with it and their switches wait.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/shortcuts/bare_keys_switch.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/row_sign.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/me_functions.dart';
import '../providers/me_providers.dart';

/// What [function] is called in the person's settings.
String _meFunctionName(AppLocalizations l10n, MeFunction function) =>
    switch (function) {
      MeFunction.calendar => l10n.meFunctionCalendar,
      MeFunction.meetings => l10n.meFunctionMeetings,
      MeFunction.calendarFeed => l10n.meFunctionCalendarFeed,
      MeFunction.discover => l10n.meFunctionDiscover,
      MeFunction.messages => l10n.meFunctionMessages,
    };

/// The sign [function] has in Me's own menu.
IconData _meFunctionSign(MeFunction function) => switch (function) {
  MeFunction.calendar => Icons.calendar_month_outlined,
  MeFunction.meetings => Icons.groups_outlined,
  MeFunction.calendarFeed => Icons.rss_feed_rounded,
  MeFunction.discover => Icons.travel_explore_outlined,
  MeFunction.messages => Icons.forum_outlined,
};

class MeFunctionsCard extends ConsumerStatefulWidget {
  const MeFunctionsCard({super.key});

  @override
  ConsumerState<MeFunctionsCard> createState() => _MeFunctionsCardState();
}

class _MeFunctionsCardState extends ConsumerState<MeFunctionsCard> {
  /// #4810 -- a change on its way: no second one until it is answered.
  bool _changing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(meHiddenFunctionsProvider);
    final hidden =
        read.value ?? const <MeFunction>{}; // empty-ok: shown until read; the switches wait for the read (#4810)
    // #4810 -- a switch acts only on the choice the person made, read: never before it is read, or after it failed
    final ready = read.hasValue && !_changing;
    Future<void> change(MeFunction function, {required bool shown}) async {
      setState(() => _changing = true);
      try {
        final ok = await runGuarded(
          context,
          domain: 'me',
          message: 'Me function switch failed',
          errorText: l10n.meFunctionsFailed,
          action: () =>
              ref.read(meFunctionCommandsProvider).set(function, shown: shown),
        );
        if (ok) ref.invalidate(meHiddenFunctionsProvider);
      } finally {
        if (mounted) setState(() => _changing = false);
      }
    }

    return Column(
      key: const ValueKey('me-functions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.meFunctionsTitle),
        Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
          child: Text(
            l10n.meFunctionsIntro,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
          ),
        ),
        for (final function in MeFunction.values)
          SwitchListTile(
            key: ValueKey('me-function-${function.wire}'),
            secondary: RowSign(_meFunctionSign(function)),
            title: Text(_meFunctionName(l10n, function)),
            // a function that lives in the calendar waits for the calendar
            subtitle: switch (function.within) {
              final parent? when hidden.contains(parent) => Text(
                l10n.meFunctionWithCalendar,
              ),
              _ => null,
            },
            value: !hidden.contains(function),
            onChanged: switch (function.within) {
              _ when !ready => null,
              final parent? when hidden.contains(parent) => null,
              _ => (shown) => change(function, shown: shown),
            },
          ),
        // #4921 S8 -- the keys without Ctrl (⌘): this device's, not the account's, so it acts at once (WCAG 2.1.4)
        SwitchListTile(
          key: const ValueKey('me-function-single-keys'),
          secondary: const RowSign(Icons.keyboard_outlined),
          title: Text(l10n.meKeysSwitch),
          subtitle: Text(l10n.meKeysSwitchDetail),
          value: bareKeysOn(ref),
          onChanged: (on) => unawaited(ref.read(bareKeysSwitchProvider.notifier).set(on: on)),
        ),
      ],
    );
  }
}
