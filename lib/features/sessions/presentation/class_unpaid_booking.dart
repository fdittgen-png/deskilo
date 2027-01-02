// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking refused because nothing pays for the class: the refusal says what the class costs and, while the business
// sells something for it, offers to buy the place. The purchase is the class directory's own dialog, which asks the
// server again what is on sale and holds the place while it is paid.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/domain/passes_by_activity.dart';
import '../../money/providers/service_category_providers.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show mayChangeLegalIdentityProvider;
import '../domain/session_booking.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_refusal.dart';
import '../providers/class_directory_provider.dart';
import '../providers/class_price_providers.dart';
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_product_providers.dart' show sessionProductsProvider;
import 'class_buy_dialog.dart';
import 'class_price_words.dart';

/// How long the refusal waits to learn whether the place is on sale; after that it is said without the offer.
const _offerWait = Duration(seconds: 5);

/// The refused booking of one class, said to the person who tried it.
class UnpaidBooking {
  UnpaidBooking(BuildContext context, WidgetRef ref, {required this.workspaceId, required this.session})
    : _context = context,
      // the row may scroll away while the notice still offers the purchase: what it needs is taken from here on
      _container = ProviderScope.containerOf(context, listen: false),
      _navigator = Navigator.of(context),
      _router = GoRouter.maybeOf(context),
      _format = businessClockFormatOf(context),
      _price = _priceOf(ref, workspaceId, session);

  final String workspaceId;
  final BookableSession session;
  final BuildContext _context;
  final ProviderContainer _container;
  final NavigatorState _navigator;
  final GoRouter? _router;
  final AppFormat _format;

  /// The price the page shows for the class; null when it was not read, and then none is said.
  final ClassPrice? _price;

  /// The price of [session] as last read; a read that failed answers none, whatever it answered before.
  static ClassPrice? _priceOf(WidgetRef ref, String workspaceId, BookableSession session) {
    final read = ref.read(classPricesProvider(workspaceId));
    // #4414 kept: the page shows the failed read; the refusal is said without a price
    return read.hasError ? null : read.value?[session.id];
  }

  /// Whether [error] says that nothing pays for the class: nothing held does, or the business has its passes off.
  static bool refuses(Object error) {
    final (:code, :details) = refusalCodeOf(error);
    return code == DkCode.dko03 ||
        code == DkCode.dko08 && SessionRefusal.of(code, details).reason == SessionBookingRefusal.paymentNeeded;
  }

  /// Says the refusal [error], with the price when it is known and "Buy this place" when the place is on sale.
  Future<void> say(Object error) async {
    final buyable = refusalCodeOf(error).code == DkCode.dko03 && await _onSale();
    if (!_context.mounted) return;
    final l10n = _context.l10n;
    final reason = knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
    AppSnack.error(
      _context,
      switch (_price) {
        final price? => l10n.classPriceRefused(reason, classAmountText(l10n, _format, price)),
        null => reason,
      },
      action: buyable
          ? SnackBarAction(
              key: const ValueKey('session-buy-place'),
              label: l10n.classPriceBuyPlace,
              onPressed: () => unawaited(_buy()),
            )
          : null,
    );
  }

  /// Whether the business sells something for the class now, or the person already holds the place unpaid. A class not
  /// open to buying is refused by the server, and an offer that cannot be read offers nothing: the refusal is said either
  /// way.
  Future<bool> _onSale() async {
    try {
      final offer = await _container
          .read(classDirectoryProvider(workspaceId))
          .offer(workspaceId, session.id)
          .timeout(_offerWait);
      return offer.products.isNotEmpty || offer.pending != null;
    } on Object catch (error, st) {
      TraceLogger.instance.warn('sessions', 'no purchase offer for a refused class', error: error, stackTrace: st);
      return false;
    }
  }

  /// The passes on offer under the activity each is for, by what the business says of its products; null while they or the
  /// categories are not read, which is no reason to hold the purchase up.
  List<PassGroup<ClassPassOption>> Function(List<ClassPassOption> passes)? _grouping(WidgetRef ref) {
    final categories = ref.watch(serviceCategoriesProvider(workspaceId)).settled;
    final products = ref.watch(sessionProductsProvider(workspaceId)).settled;
    if (categories == null || products == null) return null;
    final limits = {for (final p in products) p.id: p.categoryIds};
    return (passes) => passesByActivity(passes, categories, (pass) => limits[pass.id]);
  }

  /// Opens the purchase of a place in the class; a class booked at once is said, a held place is shown by the dialog.
  Future<void> _buy() async {
    if (!_navigator.mounted) return;
    final outcome = await showAppDialog<ClassBuyOutcome>(
      context: _navigator.context,
      builder: (_) => Consumer(
        builder: (_, ref, _) => ClassBuyDialog(
          directory: _container.read(classDirectoryProvider(workspaceId)),
          row: ClassListing(
            id: session.id,
            workspace: workspaceId,
            service: session.serviceName,
            start: session.startsAt,
            end: session.endsAt,
            capacity: session.capacity,
            left: session.placesLeft,
            price: _price?.priceMinor ?? 0,
            currency: _price?.currency,
          ),
          format: _format,
          now: _container.read(clockProvider).now,
          today: () => _container.read(businessDateOfProvider)(_container.read(clockProvider).now()),
          // the person's invoices of this business, where the purchase is paid
          onPay: (_) => _router?.push('${Routes.accountActivity}?workspace=$workspaceId'),
          grouped: _grouping(ref),
          ofTheBusiness: ref.watch(mayChangeLegalIdentityProvider),
        ),
      ),
    );
    _container
      ..invalidate(upcomingSessionsProvider(workspaceId))
      ..invalidate(memberSessionBookingsProvider)
      ..invalidate(mySessionsComposerProvider)
      // the pass bought may cover other classes too
      ..invalidate(classPricesProvider(workspaceId));
    if (outcome != null && _navigator.mounted) {
      AppSnack.success(_navigator.context, _navigator.context.l10n.sessionBookingBooked, replace: true);
    }
  }
}
