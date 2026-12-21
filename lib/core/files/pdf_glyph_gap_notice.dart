// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A PDF made on the device leaves out a character none of its embedded fonts
// can draw (a Hebrew or Arabic letter, a CJK character, a direction mark).
// The quick preview of a banded document warns before anyone prints; every
// other PDF (an invoice download, a positioned layout, a data report, a badge
// or label sheet) is downloaded or shared without that preview, so the person
// is told here, once the PDF is made, in the preview's own words. The notice
// informs and never holds the document back.
import 'dart:async';

import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/context_l10n.dart';
import '../ui/app_snack.dart';

/// Returns [runes] as the notices name them: each character followed by its
/// code point ("א (U+05D0)"), joined by commas. Shared by the quick preview's
/// warning and [PdfGlyphGapNoticeHost], so both name a character the same way.
String glyphGapList(Iterable<int> runes) => runes
    .map(
      (rune) =>
          // A combining mark alone has nothing to sit on and would be
          // invisible, so it is shown on a dotted circle.
          '${_isMark(rune) ? '\u25CC' : ''}'
          '${String.fromCharCode(rune)} (${codePointLabel(rune)})',
    )
    .join(', ');

/// Whether [rune] lies in one of the combining-mark blocks, the marks that
/// need a base to be seen.
bool _isMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036F) ||
    (rune >= 0x1AB0 && rune <= 0x1AFF) ||
    (rune >= 0x1DC0 && rune <= 0x1DFF) ||
    (rune >= 0x20D0 && rune <= 0x20FF);

/// The characters PDFs left out since the person was last told. The PDF
/// package reports each one through `PdfGlyphGaps.onGap`, which the trace
/// start-up (`installPdfGlyphGapTrace`) points here as well as at the trace;
/// [PdfGlyphGapNoticeHost] says them and empties the list.
class PdfGlyphGapNotices extends ChangeNotifier {
  // A set keeps the order the characters were first met and names each once,
  // however many documents left it out before the notice was shown.
  final Set<int> _held = <int>{};

  /// Holds [rune] until the next notice; a character already held changes
  /// nothing, so a long document does not restart the wait for every line.
  void add(int rune) {
    if (_held.add(rune)) notifyListeners();
  }

  /// Returns the characters held, in the order met, and forgets them, so a
  /// character is named in one notice only.
  List<int> take() {
    final held = _held.toList();
    _held.clear();
    return held;
  }
}

/// The app's one holder of left-out characters. App-wide because the PDF
/// package's sink is app-wide too, and is installed in `main` before any
/// widget or provider exists.
final pdfGlyphGapNotices = PdfGlyphGapNotices();

/// Tells the person, in a passing notice on whatever page is open, which
/// characters the PDF just made left out. Sits above the navigator in the
/// app's builder (next to `ClosedPageNoticeHost`), so it covers every
/// download and share there is, the Demo's included, without each screen
/// having to remember it.
class PdfGlyphGapNoticeHost extends StatefulWidget {
  const PdfGlyphGapNoticeHost({
    required this.router,
    required this.child,
    this.notices,
    super.key,
  });

  /// Whose navigator gives the notice a page to show on.
  final GoRouter router;

  /// The page tree, returned untouched.
  final Widget child;

  /// The holder to listen to; null is the app's [pdfGlyphGapNotices]. Tests
  /// pass their own so one test's characters never reach another.
  final PdfGlyphGapNotices? notices;

  /// How long the host waits after the last reported character. A document
  /// reports its characters while its pages are laid out, which can span
  /// several frames; waiting for the reports to stop gives one notice per
  /// document instead of one per character.
  static const settle = Duration(milliseconds: 300);

  @override
  State<PdfGlyphGapNoticeHost> createState() => _PdfGlyphGapNoticeHostState();
}

/// Listens to the holder and shows its characters once the reports settle.
class _PdfGlyphGapNoticeHostState extends State<PdfGlyphGapNoticeHost> {
  late final PdfGlyphGapNotices _notices = widget.notices ?? pdfGlyphGapNotices;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _notices.addListener(_held);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _notices.removeListener(_held);
    super.dispose();
  }

  /// Restarts the wait on every new character; see [PdfGlyphGapNoticeHost.settle].
  void _held() {
    _wait?.cancel();
    _wait = Timer(PdfGlyphGapNoticeHost.settle, _say);
  }

  /// Shows the held characters on the open page. Without a page yet (a PDF
  /// made during start-up) they stay held and are said with the next one.
  void _say() {
    final at = widget.router.routerDelegate.navigatorKey.currentContext;
    if (!mounted || at == null || !at.mounted) return;
    final gaps = _notices.take();
    if (gaps.isEmpty) return;
    // Queued, not replacing: the "Saved to …" of the same download must stay
    // readable, and this notice follows it.
    AppSnack.info(at, at.l10n.reportPreviewGlyphGap(glyphGapList(gaps)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
