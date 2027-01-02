// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands under a request to join, where somebody is let in. The workspace writes it; the requests never import its
// pages.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The note under a request to join; null in an app that hands in none.
final joinRequestNoteProvider = Provider<Widget?>((ref) => null, name: 'joinRequestNoteProvider');
