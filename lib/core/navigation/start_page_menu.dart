// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app's menu for a page outside the shell that is where a person starts: with nothing below it there is no way
// back, so the menu is their only way on. The page is a feature's, the menu the app's: the app wires it here.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The menu, as a drawer, for the page at a path when that is the person's start page; null everywhere else, and until
/// the composition root wires it.
final startPageMenuProvider = Provider.family<Widget?, String>((ref, path) => null);
