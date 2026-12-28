// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How much room each tool of a till layout needs to be read and touched. A cell that has less shows one key with the
// tool's name, which opens it in full size.
import 'till_layout.dart';

/// The width and height of a tool or of its cell.
typedef TillRoom = ({double width, double height});

/// The gap between two keys of a tool.
const double tillToolGap = 4;

/// The margin and the padding of a tool's card, both sides together.
const double _card = 16;

/// The line of a tool that shows what is typed or counted.
const double tillToolShownHeight = 36;

/// The rows and columns of the keypad's and the calculator's keys.
const ({int cols, int rows}) tillKeypadKeys = (cols: 3, rows: 4);
const ({int cols, int rows}) tillCalculatorKeys = (cols: 4, rows: 5);

/// The side of the smallest key of a tool: a finger's 48 on a phone; from a tablet up a cell of three rows keeps its
/// keypad, whose keys are lower there.
double tillToolKeySide({required bool phone}) => phone ? 48 : 32;

/// The height of [rows] keys of [side] with their gaps.
double tillToolKeysHeight(int rows, double side) => rows * side + (rows - 1) * tillToolGap;

/// The height of [rows] keys under the line that shows what is typed and over a row of buttons, at the reader's text size
/// [text].
double tillToolStackedHeight(int rows, double side, double text) =>
    tillToolShownHeight + tillToolKeysHeight(rows, side) + tillToolGap + 48 * (text > 1 ? text : 1);

/// The narrowest inside of a tool whose line and buttons stand beside its keys, for a cell too low to stack them.
double tillToolBesideWidth({required bool phone}) => phone ? 340 : 272;

/// The rooms any of which is enough for [kind] on a [phone] or a larger window at the reader's text size [text]; none for a
/// kind that is not a tool or that any cell can show. [content] is the room its own keys take: the notes a customer may
/// hand over, the passes.
List<TillRoom> tillToolNeeds(TillWidgetKind kind, {required bool phone, required double text, TillRoom content = (width: 0, height: 0)}) {
  final side = tillToolKeySide(phone: phone);
  double wide(int cols) => cols * side + (cols - 1) * tillToolGap + _card;
  return switch (kind) {
    TillWidgetKind.keypad => [(width: wide(tillKeypadKeys.cols), height: tillToolShownHeight + tillToolKeysHeight(tillKeypadKeys.rows, side) + _card)],
    // its two buttons, each with its words on two lines, stand under the keys or beside them
    TillWidgetKind.calculator => [
      (width: wide(tillCalculatorKeys.cols), height: tillToolStackedHeight(tillCalculatorKeys.rows, side, text) + _card),
      (width: tillToolBesideWidth(phone: phone) + _card, height: tillToolKeysHeight(tillCalculatorKeys.rows, side) + _card),
    ],
    // from a tablet up these scroll in their cell, as they always did
    _ when !phone => const [],
    TillWidgetKind.cashNotes || TillWidgetKind.studioPasses => [(width: content.width + _card, height: content.height + _card)],
    // the customer and the note, a button each
    TillWidgetKind.customerNote => [(width: 168 * text, height: 2 * 48 + _card)],
    // how many lines and what they come to; the whole basket needs its title and a line
    TillWidgetKind.basket => [(width: 100 * text, height: 140 * text)],
    _ => const [],
  };
}

/// Whether a cell of [cell] has one of the rooms in [needs].
bool tillToolFits(List<TillRoom> needs, TillRoom cell) => needs.isEmpty || needs.any((n) => cell.width >= n.width && cell.height >= n.height);
