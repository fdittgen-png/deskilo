// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app is wired from (whole_app.dart), for a scope of its own beside the person's: a visit to the made-up businesses runs the
// same app on a visitor's client (look_workspace.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// What each part of the app gets from another one. Empty outside the whole app.
final appSeamsProvider = Provider<List<Override>>((ref) => const []);
