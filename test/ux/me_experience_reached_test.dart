// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards over the states of Today, My places and the calendar that stand behind a menu, a panel or a question.
// In a process of its own: every state shows the whole app twenty times, and a process has memory for about fifteen.
import 'me_experience_test.dart' show guardMeScreens;
import 'me_reached_states.dart';

void main() => guardMeScreens(meReachedPlaces);
