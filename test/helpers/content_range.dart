// SPDX-License-Identifier: AGPL-3.0-or-later

/// The header with which a server says which rows an answer holds and how many the select matches in all. A list read
/// asks for it with its first page and ends when it holds that many rows, so the server a test plays must send it.
Map<String, String> contentRange(int rows, {int offset = 0, int? total}) => {
  'content-range':
      '${rows == 0 ? '*' : '$offset-${offset + rows - 1}'}/${total ?? rows}',
};
