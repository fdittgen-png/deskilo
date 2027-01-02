// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a person may book from Me, of every business that shows them there: read by date as far as the person looks,
// on the person's own clock. A booking uses what they hold; a class with a price also sells the pass that pays for it and
// holds the place meanwhile. What was booked is read back from the server and confirmed with the business it is booked with,
// its time there and until when it is cancelled free. A class of the business the app works in that is joined on request, or
// booked with its course, leads to that business's own page, where both are done.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/site_time_text.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/board/board_preferences.dart' show CalendarColour;
import '../../../core/ui/board/board_words.dart';
import '../../../core/ui/board/board_zones.dart';
import '../../../core/ui/open_modal.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, mayChangeLegalIdentityProvider;
import '../application/session_join_request_commands.dart' show refusedForRequest;
import '../application/session_refusal_reads.dart' show courseToBookOf;
import '../domain/class_calendar_file.dart' show classUid;
import '../domain/class_offer.dart';
import '../domain/session_booking.dart';
import '../providers/class_directory_provider.dart';
import '../providers/class_offer_providers.dart' show ClassOffers;
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';
import 'bought_passes_card.dart';
import 'class_booked_dialog.dart';
import 'class_buy_dialog.dart';
import 'class_desk.dart';
import 'class_offer_item.dart';
import 'session_booking_act.dart';

class DirectoryClassDesk implements ClassDesk {
  const DirectoryClassDesk({required this.firstWeekday, this.booking});

  final int firstWeekday;

  /// The person's booking the desk is opened for: its class is there also when no directory shows it.
  final String? booking;

  @override
  ClassGround get ground => (
    zone: const PersonalZone(),
    hours: OpenHours.always,
    options: BoardOptions(firstWeekday: firstWeekday, shown: (from: 0, to: minutesPerDay)),
    compact: false,
    colour: CalendarColour.what,
  );

  /// A week on a phone too: what is still to come this week is one scroll away, never behind another day.
  @override
  BoardPeriod firstPeriod(WidgetRef ref, {required bool wide}) => BoardPeriod.week;

  @override
  ClassOffers watch(WidgetRef ref) {
    final (:read, :classes) = ref.watch(directoryClassesProvider(booking));
    return (read: read, classes: classes?.map(ClassOffer.listed).toList(), pricesError: null);
  }

  /// The class [id] as the server last answered it.
  ClassListing? _row(WidgetRef ref, String id) =>
      ref.read(directoryClassesProvider(booking)).classes?.where((row) => row.id == id).firstOrNull;

  /// The directory tells nobody which activity a business keeps a service in.
  @override
  ActivityWords? activityOf(WidgetRef ref, ClassOffer offer) => null;

  @override
  void readAgain(WidgetRef ref) {
    readDirectoryAgain(ref);
    ref
      ..invalidate(upcomingSessionsProvider)
      ..invalidate(memberSessionBookingsProvider)
      ..invalidate(mySessionsComposerProvider);
  }

  @override
  void readUntil(WidgetRef ref, DateTime until) => ref.read(directoryUntilProvider.notifier).reach(until);

  @override
  ClassActs acts(BuildContext context, WidgetRef ref) => _DirectoryActs(context, ref, this);

  @override
  AppFormat formatOf(BuildContext context) => personalFormatOf(context);

  @override
  BoardWords wordsOf(BuildContext context) => AppBoardWords.personal(context);

  @override
  String? otherClockOf(BuildContext context, WidgetRef ref, ClassOffer offer) => switch (_row(ref, offer.session.id)) {
    final row? => classTimeThere(context, formatOf(context), row),
    null => null,
  };

  @override
  String? siteTimeOf(BuildContext context, WidgetRef ref, ClassOffer offer) => siteTimeText(
    context.l10n,
    formatOf(context),
    offer.session.startsAt,
    offer.session.endsAt,
    _row(ref, offer.session.id)?.timeZone,
  );

  @override
  String nothing(BuildContext context, WidgetRef ref) => context.l10n.classDirectoryEmpty;

  @override
  String placeOf(WidgetRef ref, ClassOffer offer) => offer.business?.name ?? '';

  @override
  String uidOf(ClassOffer offer) => classUid(offer.business?.id ?? '', offer.mine?.id ?? offer.session.id);

  /// Someone who is no member of a business finds here what they bought from it.
  @override
  Widget? above(BuildContext context, WidgetRef ref) => const BoughtPassesCard(workspace: null);
}

class _DirectoryActs implements ClassActs {
  _DirectoryActs(this.context, this.ref, this.desk);

  final BuildContext context;
  final WidgetRef ref;
  final DirectoryClassDesk desk;

  ClassDirectory get _directory => ref.read(classDirectoryProvider(null));
  AppFormat get _format => personalFormatOf(context);

  /// The present moment of the business of a class, which is rarely the selected one.
  DateTime _nowAt(ClassListing row) => ref.read(nowOfProvider)(row.workspace);

  /// The directory takes no turns on a waiting list and gives none up: a full class has no button.
  @override
  SessionActKind? of(ClassOffer offer) => switch (SessionActKind.of(offer)) {
    SessionActKind.joinList || SessionActKind.leaveList => null,
    final kind => kind,
  };

  @override
  Future<void> run(ClassOffer offer) async {
    final row = desk._row(ref, offer.session.id);
    if (row == null) return;
    return switch (of(offer)) {
      SessionActKind.cancel => _cancel(row),
      SessionActKind.pay => _buy(row),
      null => null,
      _ => _book(row),
    };
  }

  /// A place is moved on the page of its business: a guest's could not be here.
  @override
  bool moves(ClassOffer offer) => false;

  @override
  Future<bool> move(ClassOffer offer, ClassOffer to) async => false;

  /// Book uses what the person holds; this sells the pass that pays for the class.
  @override
  List<Widget> more(ClassOffer offer) => [
    if (of(offer) == SessionActKind.book && offer.price != null)
      OutlinedButton(
        key: ValueKey('class-buy-${offer.session.id}'),
        onPressed: () => switch (desk._row(ref, offer.session.id)) {
          final row? => unawaited(_buy(row)),
          null => null,
        },
        child: Text(context.l10n.classBuyAction),
      ),
  ];

  Future<void> _book(ClassListing row) async {
    if (!await _send(() => _directory.reserve(row.workspace, row.id, null), row)) return;
    await _confirm(row);
  }

  /// Says what the server now answers of [row] once it was booked, never what was asked for.
  Future<void> _confirm(ClassListing row) async {
    await _settled();
    if (!context.mounted) return;
    final l10n = context.l10n, now = desk._row(ref, row.id);
    if (now == null || now.state != SessionBookingState.booked) {
      AppSnack.success(
        context,
        now?.state == SessionBookingState.waiting ? l10n.sessionBookingJoinedUnnumbered : l10n.sessionBookingBooked,
      );
      return;
    }
    final offer = ClassOffer.listed(now), format = _format;
    final asFile = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => ClassBookedDialog(row: now, format: format, onCalendar: () => Navigator.pop(dialog, true)),
    );
    // written once the confirmation is gone: what became of the file is said on this page, not behind a dialog
    if (asFile == true && context.mounted) await desk.saveFile(context, ref, offers: [offer]);
  }

  /// The class, the business it is booked with and its day there are said before anything is given up.
  Future<void> _cancel(ClassListing row) async {
    final l10n = context.l10n, late = row.deadline?.isBefore(_nowAt(row)) ?? false;
    final when = classBookedWords(context, _format, row).when;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(late ? l10n.sessionBookingLateTitle : l10n.sessionBookingCancelTitle),
        content: Text(
          [
            if (late) l10n.sessionBookingLateBody,
            [row.service, ?row.name].join(', '),
            when,
          ].join('\n'),
          key: const ValueKey('class-cancel-what'),
        ),
        actions: [
          TextButton(
            key: const ValueKey('class-cancel-keep'),
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l10n.sessionBookingKeep),
          ),
          FilledButton(
            key: const ValueKey('class-cancel-confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.sessionBookingCancel),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    if (await _send(() => _directory.reserve(row.workspace, row.id, row.booking), row) && context.mounted) {
      AppSnack.success(context, late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled);
    }
  }

  /// Opens the purchase of a place in [row], or the one still to be paid. The place may be held, booked or let go when it
  /// closes, so the classes are read again; one booked there is confirmed as one booked here.
  Future<void> _buy(ClassListing row) async {
    final router = GoRouter.maybeOf(context), directory = _directory, format = _format;
    final nowOf = ref.read(nowOfProvider);
    // the rights are those in the business that is open: in any other one the person is a customer
    final ofTheBusiness =
        row.workspace == ref.read(currentWorkspaceProvider).settled?.id && ref.read(mayChangeLegalIdentityProvider);
    final outcome = await showAppDialog<ClassBuyOutcome>(
      context: context,
      builder: (_) => ClassBuyDialog(
        directory: directory,
        row: row,
        format: format,
        now: () => nowOf(row.workspace),
        // that clock stands on the business's own time, so its date is the business's day
        today: () => nowOf(row.workspace),
        ofTheBusiness: ofTheBusiness,
        // the person's invoices of that business, where the purchase is paid
        onPay: (_) => router?.push('${Routes.accountActivity}?workspace=${row.workspace}'),
      ),
    );
    if (!context.mounted) return;
    desk.readAgain(ref);
    if (outcome != null) await _confirm(row);
  }

  /// Sends [command] about [row] and reads the classes again; true once it is done. A refusal is said in words.
  Future<bool> _send(Future<void> Function() command, ClassListing row) async {
    try {
      await command();
      if (context.mounted) desk.readAgain(ref);
      return context.mounted;
    } on Object catch (error, stack) {
      TraceLogger.instance.warn('sessions', 'a class directory command failed', error: error, stackTrace: stack);
      if (!context.mounted) return false;
      desk.readAgain(ref);
      final l10n = context.l10n, router = GoRouter.maybeOf(context);
      final course = courseToBookOf(error) != null;
      final leads =
          router != null &&
          (course || refusedForRequest(error)) &&
          row.workspace == ref.read(currentWorkspaceProvider).value?.id;
      AppSnack.error(
        context,
        knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed,
        action: leads
            ? SnackBarAction(
                key: ValueKey('class-ask-${row.id}'),
                label: course ? l10n.courseLook : l10n.sessionRequestAsk,
                onPressed: () => _leaveFor(router, row.id),
              )
            : null,
      );
      return false;
    }
  }

  /// Opens [classId] on the page of its business, which would lie under the directory's window and what stands over it.
  void _leaveFor(GoRouter router, String classId) {
    Navigator.of(context, rootNavigator: true).popUntil((route) => route.settings is Page);
    router.go(Uri(path: Routes.sessionBooking, queryParameters: {'session': classId}).toString());
  }

  /// Waits until the classes asked for again are there, or could not be read, which the page says.
  Future<void> _settled() {
    final done = Completer<void>();
    final waiting = ref.listenManual(directoryClassesProvider(desk.booking), fireImmediately: true, (_, now) {
      if (!now.read.isLoading && !done.isCompleted) done.complete();
    });
    return done.future.whenComplete(waiting.close);
  }
}
