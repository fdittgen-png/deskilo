// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a person may book, in Me's peek: those of every business that shows them there, or the one of a booking that
// was opened from Me's calendar with the other dates of its class.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/scoped_messenger.dart';
import 'class_offer_details.dart';
import 'class_offers_board.dart';
import 'directory_class_desk.dart';

class ClassDirectoryPanel extends StatelessWidget {
  const ClassDirectoryPanel({this.booking, super.key});

  /// The person's booking it is opened for.
  final String? booking;

  @override
  Widget build(BuildContext context) {
    final booking = this.booking, title = context.l10n.sessionBookingTitle;
    final desk = DirectoryClassDesk(firstWeekday: weekStartOf(personalFormatOf(context)), booking: booking);
    return ScopedMessenger(
      child: booking != null
          ? ClassOfferDetails(desk: desk, classId: booking)
          : Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    ListTile(
                      leading: const CloseButton(),
                      title: Text(title, style: Theme.of(context).textTheme.titleLarge),
                    ),
                    Expanded(
                      child: ClassOffersBoard(desk: desk, name: title),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
