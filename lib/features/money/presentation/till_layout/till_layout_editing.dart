// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- what the layout editor holds while it edits: the layout, the version the server last answered, the page and
// size shown, the cell selected, whether there are changes not saved and whether a command runs. The screen listens to
// it; every change goes through one of its methods.
import 'package:flutter/foundation.dart';

import '../../domain/till_layout.dart';
import '../../domain/till_layout_edits.dart';

class TillLayoutEditing extends ChangeNotifier {
  TillLayout? layout;
  int version = 0;
  bool loaded = false;
  bool dirty = false;
  bool busy = false;
  int page = 0;
  int? selected;

  /// Whether the preview shows on a narrow window (#4448 C); a wide one always shows it beside the canvas.
  bool preview = false;

  void togglePreview() {
    preview = !preview;
    notifyListeners();
  }
  TillLayoutSize size = TillLayoutSize.phone;

  /// The draft read (or, with none, the published layout as a new draft's start); null asks for a template.
  void loadedWith({TillLayout? draft, TillLayout? published}) {
    layout = draft ?? (published == null ? null : TillLayout(name: published.name, pages: published.pages, orientation: published.orientation));
    version = draft?.version ?? 0;
    // #4600 -- opened again as it was held when saved
    if (layout?.orientation case final held?) size = size.base.held(held);
    dirty = draft == null && published != null;
    loaded = true;
    notifyListeners();
  }

  void start(TillLayout fromTemplate) {
    layout = fromTemplate;
    dirty = true;
    notifyListeners();
  }

  TillGrid? get grid => layout == null ? null : tillEditGrid(layout!.pages[page], size);

  /// #4600 -- whether the grid shown is a turned one the page does not have yet: it is stored once edited.
  bool get turnedUnsaved => layout != null && size != size.base && layout!.pages[page].grids[size] == null;

  void replaceGrid(TillGrid g, {int? select}) {
    final l = layout!;
    final p = l.pages[page];
    final pages = [...l.pages]..[page] = TillPage(name: p.name, grids: {...p.grids, size: g});
    layout = l.withPages(pages);
    selected = select;
    dirty = true;
    notifyListeners();
  }

  void step(TillCellStep s) {
    final next = stepCell(grid!, selected!, s);
    if (next != null) replaceGrid(next, select: selected);
  }

  /// A drag's drop: cell [index] at [col], [row]; nothing changes where it would not fit.
  void moveTo(int index, int col, int row) {
    final next = moveCellTo(grid!, index, col, row);
    if (next != null) replaceGrid(next, select: index);
  }

  /// A resize handle's release: cell [index] at [colSpan] by [rowSpan]; nothing changes where it would not fit.
  void resizeTo(int index, int colSpan, int rowSpan) {
    final next = resizeCellTo(grid!, index, colSpan, rowSpan);
    if (next != null) replaceGrid(next, select: index);
  }

  void remove() => replaceGrid(removeCell(grid!, selected!));

  void showPage(int p) {
    page = p;
    selected = null;
    notifyListeners();
  }

  /// Another size, held the way the till is held when it was chosen (#4600), else its usual way.
  void showSize(TillLayoutSize s) {
    final held = layout?.orientation;
    size = held == null ? s : s.base.held(held);
    selected = null;
    notifyListeners();
  }

  /// #4600 -- the till held [o]: the grid of that orientation is shown, and the layout keeps it (the board turns to it once
  /// published), a change to save like any other.
  void turn(TillOrientation o) {
    size = size.base.held(o);
    selected = null;
    if (layout != null && layout!.orientation != o) {
      layout = layout!.heldAs(o);
      dirty = true;
    }
    notifyListeners();
  }

  void select(int i) {
    selected = i;
    notifyListeners();
  }

  void running({required bool on}) {
    busy = on;
    notifyListeners();
  }

  /// A save answered [savedVersion]; a publish keeps the draft's version.
  void done({int? savedVersion}) {
    if (savedVersion != null) version = savedVersion;
    dirty = false;
    notifyListeners();
  }
}
