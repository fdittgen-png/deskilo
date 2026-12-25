// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards over the states of Me that stand behind a menu, a panel or a question, and over the old Me. In a
// process of its own: every state shows the whole app twenty times.
import 'me_experience_test.dart' show guardMeScreens;
import 'me_reached_states.dart';

void main() => guardMeScreens(meReachedScreens);
