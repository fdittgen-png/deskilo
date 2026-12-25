// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards (me_guards.dart) over every page of Me in every state the table lists (me_screens.dart).
import 'me_guards.dart' show guardMeScreens;
import 'me_screens.dart';

void main() => guardMeScreens(meScreens);
