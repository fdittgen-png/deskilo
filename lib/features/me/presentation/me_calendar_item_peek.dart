// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S9 -- a date of the person's calendar looked at in Me's peek (ME_DESIGN_LANGUAGE.md §7.3): what it is, where, when
// (also on its business's clock, when that differs), a document's number and amount, and at most one button, which opens
// it where it belongs.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/me_calendar.dart';
import '../providers/me_calendar_providers.dart';
import 'me_calendar_style.dart';

class MeCalendarItemPeek extends ConsumerWidget {
  const MeCalendarItemPeek({super.key, required this.item, this.onOpen});

  final MeCalendarItem item;

  /// Opens the date where it belongs; null when it has no page of its own.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme, l10n = context.l10n;
    final format = personalFormatOf(context), taught = item.kind == MeCalendarKind.teaching;
    final hue = item.businessId.isEmpty ? t.accent : t.sourceHueOf(item.businessId);
    final until = item.allDay ? null : item.until;
    final when = [
      if (item.allDay)
        '${format.dates(DateShape.weekdayDate).format(item.shownOn)}, ${meCalendarTimeOf(l10n, format, item)}'
      else
        format.dateTime(item.at),
      if (until != null) format.time(until),
    ].join(' – ');
    Widget line(IconData icon, String said, String key) => Padding(
      padding: const EdgeInsets.only(bottom: MeSpace.s3),
      child: Row(
        children: [
          Icon(icon, color: t.secondaryText),
          const SizedBox(width: MeSpace.s3),
          Expanded(child: Text(said, key: ValueKey(key), style: text.bodyLarge)),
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
                    foregroundColor: hue,
                    child: Icon(meDateIcon(item.kind)),
                  ),
                  const SizedBox(width: MeSpace.s3),
                  Expanded(child: Text(meCalendarTitleOf(l10n, item), style: text.titleLarge)),
                  IconButton(
                    key: const ValueKey('me-calendar-peek-close'),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: MeSpace.s5),
              line(Icons.label_outline, meCalendarItemKind(l10n, item), 'me-calendar-peek-kind'),
              if (item.business.isNotEmpty) line(Icons.storefront_outlined, item.business, 'me-calendar-peek-place'),
              line(Icons.schedule, when, 'me-calendar-peek-when'),
              if (meCalendarSiteTimeText(l10n, format, item, ref.watch(meCalendarZonesProvider)) case final there?)
                line(Icons.public, there, 'me-calendar-peek-there'),
              if (meCalendarDocumentText(l10n, format, item) case final document?)
                line(Icons.receipt_long_outlined, document, 'me-calendar-peek-document'),
              if (onOpen case final open?) ...[
                const Spacer(),
                FilledButton.icon(
                  key: taught ? const ValueKey('me-calendar-peek-roster') : const ValueKey('me-calendar-peek-open'),
                  icon: Icon(taught ? Icons.groups_outlined : Icons.open_in_new),
                  label: Text(
                    taught
                        ? l10n.sessionRosterTitle
                        : item.kind.received
                        ? l10n.meCalendarOpenReceived
                        : l10n.meCalendarOpenBusiness(item.business),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    open();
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
