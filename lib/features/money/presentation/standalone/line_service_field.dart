// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The service a line sells, picked from the catalogue, with a way to make a new one without leaving the document.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_new_item.dart';
import '../../domain/invoice_services.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import 'line_pricing.dart';
import 'standalone_line_form.dart';

/// Opens the form of a new service and answers the one that was made; null when none was.
typedef NewLineService = Future<InvoiceService?> Function();

/// The catalogue service the line [form] is picked from: its name, price, unit, rate and supply fill the line in; "no
/// service" keeps a line of the person's own.
class LineServiceField extends ConsumerWidget {
  const LineServiceField({
    super.key,
    required this.index,
    required this.form,
    required this.services,
    required this.enabled,
    required this.onChanged,
    this.pricing,
    this.onNew,
  });

  final int index;
  final StandaloneLineForm form;
  final List<InvoiceService> services;
  final bool enabled;
  final VoidCallback onChanged;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  /// Makes a new service; null for a person who may not.
  final NewLineService? onNew;

  /// The value of "no service": no service has it as its id.
  static const _none = '';

  /// Puts [service] on the line, or frees it; [made] for a service made from this line, which leaves what was typed.
  void _take(BuildContext context, InvoiceService? service, {bool made = false}) {
    if (service?.id == form.serviceId) return;
    final currency = ProviderScope.containerOf(context, listen: false).read(invoicingBusinessProvider).currency;
    final locale = appFormatOf(context).locale;
    form.pick(
      service,
      priceText: service == null ? '' : amountInputText(service.priceCents, currency: currency, locale: locale),
      keepTyped: made,
    );
    onChanged();
    if (pricing case final prices?) unawaited(prices.ask(form));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = form.serviceId;
    final known = services.any((s) => s.id == held);
    final make = onNew;
    return DropdownWithNew(
      dropdownKey: ValueKey('standalone-line-$index-service'),
      newKey: ValueKey('standalone-line-$index-service-new'),
      label: l.standaloneInvoiceLineService,
      help: HelpDot(l.standaloneInvoiceLineService, anchor: MoneyHelpAnchor.moneyLineService),
      value: held ?? _none,
      items: [
        (_none, l.standaloneInvoiceLineNoService),
        // a service that is retired since stays shown on the line that holds it
        if (held != null && !known) (held, form.pickedName ?? form.description.text),
        for (final s in services) (s.id, s.name),
      ],
      newLabel: l.servicesNew,
      onNew: make == null || !enabled
          ? null
          : () async {
              final service = await make();
              if (service != null && context.mounted) _take(context, service, made: true);
            },
      onChanged: enabled ? (id) => _take(context, services.where((s) => s.id == id).firstOrNull) : null,
    );
  }
}
