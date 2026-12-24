// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1, #4921 -- the phone calendar's rows and its business chips: a date as a Me card in its business's hue, and
// the businesses as chips in those hues.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../domain/me_calendar.dart';
import '../providers/me_calendar_providers.dart';
import 'kit/me_source_chip.dart';
import 'kit/me_tokens.dart';
import 'me_calendar_style.dart';

/// One date: its kind in its business's colour, what it is, when and where, and for a document received its number
/// and amount.
class MeCalendarRow extends ConsumerWidget {
  const MeCalendarRow({super.key, required this.item, required this.color, required this.onOpen});

  final MeCalendarItem item;
  final Color color;
  final ValueChanged<MeCalendarItem> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final kind = meCalendarItemKind(l10n, item);
    // #5224 -- a business on another clock: its time there too, seen and read out
    final site = meCalendarSiteTimeText(l10n, format, item, ref.watch(meCalendarZonesProvider));
    final amount = item.amountMinor;
    final number = item.number;
    final money = amount == null ? null : format.moneyNamed(item.currency ?? '').formatMinor(amount);
    final t = MeTokens.of(context);
    // #4921 -- a Me card: the business's hue as a stripe at its start, the date's kind in that hue.
    final tile = ListTile(
      key: ValueKey('me-calendar-item-${item.key}'),
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.cardAll),
      leading: CircleAvatar(
        radius: MeLayout.avatarRadiusLarge,
        backgroundColor: color.withValues(alpha: meCalendarTint),
        foregroundColor: color,
        child: Icon(meDateIcon(item.kind)),
      ),
      title: Text(
        item.title.isEmpty ? kind : item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        // #5224 -- read out whole: day, hours, what, where, and its own clock's time
        semanticsLabel: meCalendarSpokenLabel(l10n, format, item, site),
      ),
      // the amount on a line of its own: beside the title it would take the tile's width on a narrow phone
      subtitle: Text(
        [
          [meCalendarTimeOf(l10n, format, item), if (item.business.isNotEmpty) item.business, if (item.title.isNotEmpty && kind.isNotEmpty) kind].join(' · '),
          ?site,
          if (money != null && number != null) l10n.meCalendarInvoiceLine(number, money),
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => onOpen(item),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: MeSpace.s2),
      child: Material(
        color: t.surface,
        borderRadius: MeRadius.cardAll,
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(start: BorderSide(color: color, width: MeSpace.s1)),
          ),
          child: tile,
        ),
      ),
    );
  }
}

/// The businesses as chips in their hues, "All" first; scrolled sideways when they do not fit.
class MeCalendarBusinessChips extends StatelessWidget {
  const MeCalendarBusinessChips({super.key, required this.businesses, required this.business, required this.onBusiness});

  final Map<String, String> businesses;
  final String? business;
  final ValueChanged<String?> onBusiness;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.meCalendarBusinessFilter,
      container: true,
      child: EdgeFadeScroll(
        key: const ValueKey('me-calendar-business'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
          child: Row(
            children: [
              MeSourceChip(
                chipKey: const ValueKey('me-calendar-business-all'),
                label: l10n.meCalendarAllBusinesses,
                icon: Icons.layers_outlined,
                selected: business == null,
                onSelected: () => onBusiness(null),
              ),
              for (final e in businesses.entries) ...[
                const SizedBox(width: MeSpace.s2),
                MeSourceChip(
                  chipKey: ValueKey('me-calendar-business-${e.key}'),
                  label: e.value,
                  hue: meCalendarBusinessColor(context, e.key),
                  selected: business == e.key,
                  onSelected: () => onBusiness(e.key),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
