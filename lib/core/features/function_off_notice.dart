// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a function that is switched off, for the features that do not know the business's switches: they name the
// function by its key, and the composition root says who draws the words.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Draws that the function of a key is switched off, with the way to switch it on or whom to ask; null until wired.
final functionOffNoticeProvider = Provider<Widget Function(String featureKey)?>((ref) => null);
