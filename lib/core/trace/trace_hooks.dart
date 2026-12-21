// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/server_error.dart';
import '../files/pdf_glyph_gap_notice.dart';
import 'trace_logger.dart';

/// Builds the app's file-backed [TraceLogger]: entries persist to
/// `<application support>/deskilo-trace.log` (#144).
TraceLogger createAppTraceLogger() => TraceLogger(
  directoryProvider: getApplicationSupportDirectory,
  errorCodeOf: serverErrorCode,
);

/// Routes framework and platform errors through [logger] without changing
/// existing crash semantics: the previous [FlutterError.onError] handler
/// still runs, and [PlatformDispatcher.onError] returns false so errors
/// keep propagating exactly as before (#144).
///
/// #4416 -- there is no `runZonedGuarded` around start-up, on purpose. An
/// error no zone handles (an unawaited future, a timer, a stream with no
/// listener for its error) reaches [PlatformDispatcher.onError] on every
/// target this app ships to: Android, iOS, macOS, Windows, Linux and the web.
/// A guarded zone around `runApp` would catch the same errors a second time
/// and put the app in a zone other than the binding's, which Flutter reports
/// as a zone mismatch. Work run on another isolate reports through
/// `tracedCompute` (traced_compute.dart).
void installGlobalTraceHooks(TraceLogger logger) {
  // Installed with the error hooks so every PDF made after start-up is
  // covered, whichever screen or tool renders it.
  installPdfGlyphGapTrace(logger);
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    logger.error(
      'flutter',
      details.exceptionAsString(),
      error: details.exception,
      stackTrace: details.stack,
    );
    previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.error('platform', error.toString(), error: error, stackTrace: stack);
    return false;
  };
}

/// Routes the PDF package's report of an undrawable character to [logger] as
/// a warning in the `documents` area, and to [notices] so the person who made
/// the PDF is told (`PdfGlyphGapNoticeHost`). A character no embedded font can
/// draw is left out of the PDF; without this the omission would be silent.
/// The entry names the code point only, because the words around it may be a
/// person's name. [notices] defaults to the app's holder. Called by
/// [installGlobalTraceHooks]; public for its tests.
@visibleForTesting
void installPdfGlyphGapTrace(
  TraceLogger logger, {
  PdfGlyphGapNotices? notices,
}) {
  final holder = notices ?? pdfGlyphGapNotices;
  PdfGlyphGaps.onGap = (rune) {
    logger.warn(
      'documents',
      'a PDF left out ${codePointLabel(rune)}: no embedded font has its glyph',
    );
    holder.add(rune);
  };
}
