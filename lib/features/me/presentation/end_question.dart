// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one shape of the question before a person ends something at a business: what the act does, what is still open for
// them there, and that the act cancels none of it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/open_at_business.dart';
import '../providers/open_at_business_provider.dart';

/// Asks [title] about the business [businessId]; true once the person confirmed. The buttons carry the keys
/// `<id>-cancel` and `<id>-confirm`.
Future<bool> askToEnd(
  BuildContext context, {
  required String id,
  required String businessId,
  required String title,
  required List<String> body,
  required String action,
}) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (_) => EndQuestion(id: id, businessId: businessId, title: title, body: body, action: action),
    ) ??
    false;

/// The dialog of [askToEnd].
@visibleForTesting
class EndQuestion extends ConsumerWidget {
  const EndQuestion({
    super.key,
    required this.id,
    required this.businessId,
    required this.title,
    required this.body,
    required this.action,
  });

  final String id, businessId, title, action;
  final List<String> body;

  /// Draws the question; it can be confirmed once what is open has been said, or said to be unknown.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final open = switch (ref.watch(openAtBusinessProvider(businessId))) {
      AsyncData(:final value) => value,
      // #4414 kept: the question says that what is open is not known, and can still be answered
      AsyncError() => OpenAtBusiness.unknown,
      _ => null,
    };
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final words in body)
            Padding(
              padding: const EdgeInsets.only(bottom: MeSpace.s3),
              child: Text(words),
            ),
          if (open == null)
            const LoadingView()
          else ...[
            Text(_places(context, open), key: const ValueKey('me-open-places')),
            Text(
              switch (open.invoices) {
                final count? => l10n.meOpenInvoices(count),
                null => l10n.meOpenInvoicesUnknown,
              },
              key: const ValueKey('me-open-invoices'),
            ),
            const SizedBox(height: MeSpace.s3),
            Text(l10n.meOpenStays, key: const ValueKey('me-open-stays')),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: ValueKey('$id-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: ValueKey('$id-confirm'),
          onPressed: open == null ? null : () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    );
  }

  /// The booked places of [open] in words, with the last day they were asked for.
  String _places(BuildContext context, OpenAtBusiness open) {
    final l10n = context.l10n;
    final (places, until) = (open.places, open.until);
    if (places == null || until == null) return l10n.meOpenPlacesUnknown;
    final day = personalFormatOf(context).calendarDay(until);
    return places.more ? l10n.meOpenPlacesMore(places.count, day) : l10n.meOpenPlaces(places.count, day);
  }
}
