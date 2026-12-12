// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S9 -- a class the person took or a session they taught, looked at in Me's peek (ME_DESIGN_LANGUAGE.md §7.3):
// its kind with its glyph, the place, the time, and at most one action -- the roster of a session they teach. It
// replaces the plain alert dialog #4993 opened, so a calendar item is seen as every other Me item is.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/me_calendar.dart';
import 'kit/me_tokens.dart';
import 'me_calendar_style.dart';

class MeCalendarItemPeek extends StatelessWidget {
  const MeCalendarItemPeek({super.key, required this.item, this.onRoster});

  final MeCalendarItem item;

  /// Opens the session's roster; null when there is none to open (a class taken, not taught).
  final VoidCallback? onRoster;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final when = [
      format.dateTime(item.at),
      if (item.until case final end?) format.time(end),
    ].join(' – ');
    Widget line(IconData icon, String text, String key) => Padding(
      padding: const EdgeInsets.only(bottom: MeSpace.s3),
      child: Row(
        children: [
          Icon(icon, color: t.secondaryText),
          const SizedBox(width: MeSpace.s3),
          Expanded(
            child: Text(
              text,
              key: ValueKey(key),
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
    return Material(
      key: const ValueKey('me-calendar-peek'),
      color: t.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(MeSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: t.accentTint,
                    foregroundColor: t.accent,
                    child: Icon(meDateIcon(item.kind)),
                  ),
                  const SizedBox(width: MeSpace.s3),
                  Expanded(
                    child: Text(
                      meCalendarTitleOf(l10n, item),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('me-calendar-peek-close'),
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: MeSpace.s5),
              line(
                Icons.label_outline,
                meCalendarKindLabel(l10n, item.kind),
                'me-calendar-peek-kind',
              ),
              line(
                Icons.storefront_outlined,
                item.business,
                'me-calendar-peek-place',
              ),
              line(Icons.schedule, when, 'me-calendar-peek-when'),
              if (onRoster case final roster?) ...[
                const Spacer(),
                FilledButton.icon(
                  key: const ValueKey('me-calendar-peek-roster'),
                  icon: const Icon(Icons.groups_outlined),
                  label: Text(l10n.sessionRosterTitle),
                  onPressed: () {
                    Navigator.of(context).pop();
                    roster();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
