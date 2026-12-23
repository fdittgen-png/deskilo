// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address of one class of the roster. Where the window has room and the address says which day it came from, the
// class stands beside that day's list; else its people are the page.
import 'package:flutter/widgets.dart';

import 'session_roster_day_screen.dart';
import 'session_roster_screen.dart';

/// One class's people under their own address, beside the day's list or as the page.
class SessionRosterOnePage extends StatelessWidget {
  const SessionRosterOnePage({required this.sessionId, this.day, this.mine, super.key});

  final String sessionId;

  /// The day whose list the class was opened from; null when it was opened from elsewhere.
  final DateTime? day;

  /// The scope of that list, when the reader chose one.
  final bool? mine;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // content-fit: the day's list and the people stand side by side from the width the day page needs for both
    builder: (context, box) => day != null && box.maxWidth >= rosterBesideFrom
        ? SessionRosterDayScreen(initialDay: day, mine: mine, sessionId: sessionId)
        : SessionRosterScreen(sessionId: sessionId),
  );
}
