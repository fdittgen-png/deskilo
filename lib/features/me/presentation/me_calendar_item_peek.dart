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
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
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
    final t = MeTokens.of(context), l10n = context.l10n;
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
    Widget line(IconData icon, String said, String key) => MeFact(icon, said, key: ValueKey(key));
    return MeSheet(
      key: const ValueKey('me-calendar-peek'),
      title: meCalendarTitleOf(l10n, item),
      face: CircleAvatar(
        backgroundColor: t.accentTint,
        foregroundColor: hue,
        child: Icon(meDateIcon(item.kind)),
      ),
      closeKey: const ValueKey('me-calendar-peek-close'),
      fills: true,
      button: switch (onOpen) {
        null => null,
        final open => FilledButton.icon(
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
      },
      child: ListView(
        padding: const EdgeInsets.only(top: MeSpace.s3),
        children: [
          line(Icons.label_outline, meCalendarItemKind(l10n, item), 'me-calendar-peek-kind'),
          if (item.business.isNotEmpty)
            MeFact.faced(
              BusinessFace(id: item.businessId, name: item.business, here: false, size: MeFact.faceSize),
              item.business,
              key: const ValueKey('me-calendar-peek-place'),
            ),
          if (item.place case final place?) line(Icons.place_outlined, place, 'me-calendar-peek-at'),
          line(Icons.schedule, when, 'me-calendar-peek-when'),
          if (meCalendarSiteTimeText(l10n, format, item, ref.watch(meCalendarZonesProvider)) case final there?)
            line(Icons.public, there, 'me-calendar-peek-there'),
          if (businessDateWords(ref, l10n, format, item.businessId) case final there?)
            line(Icons.event_repeat_outlined, there, 'me-calendar-peek-date-there'),
          if (item.billedAs case final name?) line(Icons.person_outline, name, 'me-calendar-peek-billed-as'),
          if (meCalendarDocumentText(l10n, format, item) case final document?)
            line(Icons.receipt_long_outlined, document, 'me-calendar-peek-document'),
        ],
      ),
    );
  }
}
