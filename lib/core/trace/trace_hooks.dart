// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/server_error.dart';
import '../failure/app_failure.dart' show ReadRefusal;
import '../files/pdf_glyph_gap_notice.dart';
import 'redaction.dart';
import 'trace_logger.dart';
import 'trace_place.dart';

/// Builds the app's file-backed [TraceLogger]: entries persist to
/// `<application support>/deskilo-trace.log` (#144).
TraceLogger createAppTraceLogger() => TraceLogger(
  directoryProvider: getApplicationSupportDirectory,
  errorCodeOf: traceErrorCode,
  serverNumberOf: serverFailureNumber,
);

/// The code the trace keeps of [error]: the server's own, or, for a refusal a
/// feature has already read, the code of its meaning and else the code of the
/// answer behind it.
@visibleForTesting
String? traceErrorCode(Object error) => switch (error) {
  ReadRefusal(:final meaningCode?) => meaningCode,
  ReadRefusal(:final cause?) => serverErrorCode(cause),
  _ => serverErrorCode(error),
};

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
///
/// A framework error is kept with where it happened: the library that reports
/// it, what it was doing, and the pattern of the page ([TracePlace]).
///
/// In a [release] build Flutter's own console output is no help after the
/// first error: it prints "Another exception was thrown: " and the name of a
/// class. So the text of the error itself goes to [console] there. A debug
/// build prints it in full already. An error Flutter marks as silent (an image
/// that did not load) stays silent on the console; the trace keeps it.
void installGlobalTraceHooks(
  TraceLogger logger, {
  bool release = kReleaseMode,
  void Function(String line)? console,
}) {
  // Installed with the error hooks so every PDF made after start-up is
  // covered, whichever screen or tool renders it.
  installPdfGlyphGapTrace(logger);
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = _withPlace(details.exceptionAsString(), [
      ?details.library,
      // The words of the line; printed as a node it is the name of its class in a release build.
      ?details.context?.toDescription(),
    ]);
    logger.error(
      'flutter',
      text,
      error: details.exception,
      stackTrace: details.stack,
    );
    // Masked like the exported log: a console is read over the shoulder.
    if (release && !details.silent) (console ?? debugPrint)(redactTraceLine(text));
    previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.error('platform', _withPlace(error.toString(), const []), error: error, stackTrace: stack);
    return false;
  };
}

/// [text] with where it happened behind it: the [parts] that are known and the pattern of the page.
String _withPlace(String text, List<String> parts) {
  final place = [...parts, if (TracePlace.pattern?.call() case final page?) 'on $page'].join(', ');
  return place.isEmpty ? text : '$text | $place';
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
