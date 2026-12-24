// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the words of a layout look: its alignments and styles in the terms of the PDF library.
import 'package:deskilo_document_model/layout_model.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_style.dart';

/// The alignment [a] asks for.
pw.TextAlign layoutTextAlign(LayoutAlign a) => switch (a) {
      LayoutAlign.left => pw.TextAlign.left,
      LayoutAlign.center => pw.TextAlign.center,
      LayoutAlign.right => pw.TextAlign.right,
    };

/// The look of the style [s], [bold] where the design says so.
pw.TextStyle layoutTextStyle(LayoutStyle s, bool bold) => switch (s) {
      LayoutStyle.heading => pw.TextStyle(
          fontSize: reportHeadingSize,
          fontWeight: pw.FontWeight.bold,
          color: reportInk),
      LayoutStyle.subheading => pw.TextStyle(
          fontSize: reportSubheadingSize,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: reportSubheadingTracking,
          color: reportMuted),
      LayoutStyle.body => pw.TextStyle(
          fontSize: reportBodySize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: reportInk),
      LayoutStyle.small => pw.TextStyle(
          fontSize: reportSmallSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: reportMuted),
    };
