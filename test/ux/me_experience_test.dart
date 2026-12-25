// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards (me_guards.dart) over Today, the calendar, the places, the messages and Discover in every state the
// table lists (me_screens.dart). My data and the account stand in me_experience_data_test.dart: one process has no memory for all.
import 'me_guards.dart';
import 'me_screens.dart';

void main() => guardMeScreens([...meScreens.where((s) => !isMineOrAccount(s))]);
