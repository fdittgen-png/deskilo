// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a report layout: its elements and the attributes of each.

/// The vocabulary, as tag and attribute names. `describe` and the
/// generated how-to block read THESE, so documentation cannot list an
/// element the reader does not accept.
abstract final class LayoutXml {
  static const String root = 'report-layout';
  static const String version = '1';

  static const String attrVersion = 'version';
  static const String attrPage = 'page';
  static const String attrMargin = 'margin';
  static const String attrMarginTop = 'margin-top';
  static const String attrMarginBottom = 'margin-bottom';

  static const String header = 'header';
  static const String continuation = 'continuation';
  static const String body = 'body';
  static const String footer = 'footer';
  static const String recipient = 'recipient';

  static const String text = 'text';
  static const String image = 'image';
  static const String rule = 'rule';
  static const String spacer = 'spacer';
  static const String table = 'table';
  static const String col = 'col';
  static const String row = 'row';
  static const String cell = 'cell';
  static const String box = 'box';
  static const String columns = 'columns';
  static const String column = 'column';
  static const String markup = 'markup';

  static const String attrX = 'x';
  static const String attrY = 'y';
  static const String attrW = 'w';
  static const String attrH = 'h';
  static const String attrHeight = 'height';
  static const String attrStyle = 'style';
  static const String attrAlign = 'align';
  static const String attrBold = 'bold';
  static const String attrName = 'name';
  static const String attrFit = 'fit';
  static const String attrSize = 'size';
  static const String attrWindow = 'window';

  /// Elements allowed inside a zone, a box or a column.
  static const List<String> content = [
    text, image, rule, spacer, table, box, columns, markup, //
  ];

  /// The attributes every content element accepts.
  static const List<String> frameAttributes = [attrX, attrY, attrW, attrH];

  /// The zones of a page: the children of the root that hold content.
  static const List<String> zones = [header, continuation, body, footer];

  /// Every attribute the reader reads, by the element it reads it on. An attribute that stands here and is not read, or
  /// is read and does not stand here, is found by the test of the strict reader.
  static const Map<String, List<String>> attributes = {
    root: [attrVersion, attrPage, attrMargin, attrMarginTop, attrMarginBottom],
    header: [attrHeight, attrY],
    continuation: [attrHeight, attrY],
    body: [attrHeight, attrY],
    footer: [attrHeight, attrY],
    recipient: [attrWindow, ...frameAttributes],
    text: [attrStyle, attrAlign, attrBold, ...frameAttributes],
    image: [attrName, attrFit, attrAlign, ...frameAttributes],
    rule: frameAttributes,
    spacer: [attrSize, ...frameAttributes],
    table: frameAttributes,
    col: [attrW, attrAlign],
    row: [attrBold],
    cell: [attrAlign],
    box: frameAttributes,
    columns: frameAttributes,
    column: [],
    markup: frameAttributes,
  };
}
