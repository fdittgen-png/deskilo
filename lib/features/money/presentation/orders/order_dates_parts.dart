// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days of an order and of its lines on the order's screens: the facts a line shows (the day it is wanted by, the
// day it ships and whether that is after the day wanted), the date field of a line in the order editor, locked while
// the order's own day is set, and the card and the sheet where the seller sets the ship days, which change no
// revision. The order's day replaces its lines' days; the server applies that rule, and the screens show it.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../quotes/quote_text.dart';
import '../standalone/line_facts.dart';
import '../standalone/standalone_line_form.dart' show StandaloneLineForm;
import 'order_text.dart';

/// The facts of a line's days, as the server gave them: the day it is wanted by unless [wanted] is false (the editor
/// shows that one in its field), and the day it ships, said late when it falls after the day wanted.
List<LineFact> orderLineDateFacts(
  BuildContext context,
  OrderLineDates? dates, {
  required String keyPrefix,
  bool wanted = true,
}) {
  if (dates == null) return const [];
  final l10n = context.l10n;
  return [
    if (wanted && dates.requestedOn != null)
      LineFact(
        key: '$keyPrefix-wanted-by',
        icon: Icons.event_outlined,
        text: l10n.orderWantedBy(quoteDate(context, dates.requestedOn!)),
      ),
    if (dates.shipOn case final day?)
      LineFact(
        key: '$keyPrefix-ships-on',
        icon: Icons.local_shipping_outlined,
        text: dates.lateVsRequested
            ? l10n.orderShipsAfterWanted(quoteDate(context, day))
            : l10n.orderShipsOn(quoteDate(context, day)),
      ),
  ];
}

/// The day one line of the order editor is wanted by. While the order's own [orderDay] is set the line takes it: the
/// field shows that day, is locked and says why.
class OrderLineWantedField extends StatelessWidget {
  const OrderLineWantedField({
    super.key,
    required this.line,
    required this.fieldKey,
    required this.orderDay,
    required this.locked,
    required this.onChanged,
  });

  final StandaloneLineForm line;

  /// The key of the date field itself, which a test or a task recording drives.
  final String fieldKey;
  final DateTime? orderDay;
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fromOrder = orderDay != null;
    return AppDateField(
      key: ValueKey(fieldKey),
      label: l10n.orderFieldRequestedOn,
      value: orderDay ?? line.requestedOn,
      enabled: !locked && !fromOrder,
      helper: fromOrder ? l10n.orderLineDateSetByOrder : null,
      onChanged: (d) {
        line.requestedOn = d.date;
        onChanged();
      },
    );
  }
}

/// The ship days of an order on its page: the order's own day, or that none was promised yet, whether the order is
/// late, and the way to set them while the order is not cancelled.
class OrderShipDatesCard extends StatelessWidget {
  const OrderShipDatesCard({super.key, required this.order, required this.workspaceId, required this.canSet});

  final CustomerOrder order;
  final String workspaceId;

  /// Whether the person may set them: the right that saves an order.
  final bool canSet;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return KitCard(
      key: const ValueKey('order-ship-days'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.orderShipDaysTitle),
          Text(
            switch (order.ship.shipOn) {
              final day? => l10n.orderShipsOn(quoteDate(context, day)),
              null => l10n.orderShipDaysNone,
            },
            key: const ValueKey('order-ships-on'),
            style: quiet,
          ),
          if (order.ship.late) Text(l10n.orderLateLine, key: const ValueKey('order-late')),
          if (canSet && order.status != OrderStatus.cancelled)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('order-ship-days-open'),
                onPressed: () => OrderShipDatesSheet.show(context, workspaceId: workspaceId, order: order),
                child: Text(l10n.orderShipDaysSet),
              ),
            ),
        ],
      ),
    );
  }
}

/// The sheet where the seller sets the ship days of an order: the whole order's, which every line then takes, or
/// each line's own. Saved at the version the order was read with; the server refuses a stale one.
abstract final class OrderShipDatesSheet {
  /// Opens the sheet over [order]'s lines as its page shows them; true when the ship days were saved.
  static Future<bool> show(BuildContext context, {required String workspaceId, required CustomerOrder order}) {
    final shown = order.shown;
    if (shown == null) return Future.value(false);
    final l10n = context.l10n;
    final state = _ShipDays(order, shown);
    // the sheet reads and saves through its own ref, never through the page that opened it
    return showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.orderShipDaysTitle,
        submitLabel: l10n.orderShipDaysSet,
        submitKey: const ValueKey('order-ship-days-save'),
        onSubmit: () async {
          final outcome = await ref
              .read(customerOrderCommandProvider)
              .setShipDates(workspaceId, order.id, expectedVersion: order.ship.version, input: state.input());
          if (outcome is CommandDone) {
            ref
              ..invalidate(customerOrdersProvider(workspaceId))
              ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: order.id)));
          }
          return switch (outcome) {
            CommandDone() => null,
            CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => orderRefusalText(l10n, refusal),
            _ => l10n.orderUnreached,
          };
        },
        builder: (context, refresh) => _shipFields(context, state, refresh),
      ),
    );
  }
}

/// What the seller has set so far: the order's day and each line's, as the server last answered them.
class _ShipDays {
  _ShipDays(CustomerOrder order, OrderRevision shown)
    : orderDay = order.ship.shipOn,
      lines = [
        for (final l in shown.lines)
          if (l.lineId case final id?) (id: id, label: numberedLineText(l)),
      ],
      days = {for (final l in shown.lines) ?l.lineId: shown.lineDates[l.lineId]?.shipOn};

  DateTime? orderDay;
  final List<({String id, String label})> lines;
  final Map<String, DateTime?> days;

  /// The ship days as the command takes them: the order's day alone while it is set, else every line's.
  OrderShipDatesInput input() => OrderShipDatesInput(orderDay: orderDay, lines: orderDay == null ? {...days} : const {});
}

List<Widget> _shipFields(BuildContext context, _ShipDays state, VoidCallback refresh) {
  final l10n = context.l10n;
  final fromOrder = state.orderDay != null;
  return [
    AppDateField(
      key: const ValueKey('order-ship-day-order'),
      label: l10n.orderShipDayWholeOrder,
      value: state.orderDay,
      onChanged: (d) {
        state.orderDay = d.date;
        // every line takes the order's day, and keeps it when that day is cleared, as the server stores it
        if (d.date case final day?) state.days.updateAll((_, _) => day);
        refresh();
      },
    ),
    for (final (i, line) in state.lines.indexed) ...[
      const FormGap(),
      AppDateField(
        key: ValueKey('order-ship-day-line-$i'),
        label: l10n.orderShipDayLine(line.label),
        value: state.orderDay ?? state.days[line.id],
        enabled: !fromOrder,
        helper: fromOrder ? l10n.orderLineDateSetByOrder : null,
        onChanged: (d) {
          state.days[line.id] = d.date;
          refresh();
        },
      ),
    ],
  ];
}
