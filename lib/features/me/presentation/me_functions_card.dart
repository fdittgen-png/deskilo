// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- the person's own choice of what their Me space shows: a switch per function they may hide. A hidden function
// leaves their Me menu and pages, on every device they use; switching it back shows it again with nothing lost. Home,
// their spaces, My data and Me itself are always there and are not listed. Meetings and the calendar's export live in
// the calendar: while the calendar is hidden, they are hidden with it and their switches wait.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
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

class MeFunctionsCard extends ConsumerWidget {
  const MeFunctionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // empty-ok: every switch shows on until the person's own choice is read
    final hidden =
        ref.watch(meHiddenFunctionsProvider).value ?? const <MeFunction>{};
    Future<void> change(MeFunction function, {required bool shown}) async {
      final ok = await runGuarded(
        context,
        domain: 'me',
        message: 'Me function switch failed',
        errorText: l10n.meFunctionsFailed,
        action: () =>
            ref.read(meFunctionCommandsProvider).set(function, shown: shown),
      );
      if (ok) ref.invalidate(meHiddenFunctionsProvider);
    }

    return Column(
      key: const ValueKey('me-functions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Text(
            l10n.meFunctionsIntro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        for (final function in MeFunction.values)
          SwitchListTile(
            key: ValueKey('me-function-${function.wire}'),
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
              final parent? when hidden.contains(parent) => null,
              _ => (shown) => change(function, shown: shown),
            },
          ),
      ],
    );
  }
}
