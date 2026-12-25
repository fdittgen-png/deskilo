// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards over the states of Today and My places that stand behind a menu, a panel or a question. In a process of
// its own: every state shows the whole app twenty times, and the memory of one test run ends after ten to thirty states.
import 'me_guards.dart' show guardMeScreens;
import 'me_reached_states.dart';

void main() => guardMeScreens(meReachedPlaces);
