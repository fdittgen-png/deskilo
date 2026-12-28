// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/help/help_dot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the help symbol about [topic] that opens the guide at [anchor].
Finder helpSymbol(String topic, String anchor) => find.byWidgetPredicate(
  (Widget w) => w is HelpDot && w.topic == topic && w.anchor == anchor,
  description: 'help symbol "$topic" to $anchor',
);
