// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The experience guards (me_guards.dart) over my data and the account in every state the table lists (me_screens.dart).
import 'me_guards.dart';
import 'me_screens.dart';

void main() => guardMeScreens([...meScreens.where(isMineOrAccount)]);
