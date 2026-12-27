// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business stands in its own icon wherever it is named: not in the circle of a person, and not in a shop symbol that
// stands for all of them.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// A shop symbol beside the name of one business, or a circle around it.
final _strangeIcon = RegExp(
  r'Icons\.store\w*,\s*(?:\w+\.)*(?:workspaceName|business(?:\.name|Name)?)\b'
  r'|CircleAvatar\([^;]{0,200}?\b(?:workspaceName|(?:workspace|business|space|house)\.name)\b',
  dotAll: true,
);

void main() {
  test('no page draws a business with a circle or with the shop symbol', () {
    final offenders = [
      for (final f in handWrittenDartFilesIn(['lib']))
        if (_strangeIcon.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(offenders, isEmpty, reason: 'show a BusinessFace or a WorkspaceAvatar:\n${offenders.join('\n')}');
  });

  test('the rule can fail: the shapes it was made for are found', () {
    for (final planted in [
      'MeFact(Icons.storefront_outlined, item.workspaceName)',
      "line(Icons.storefront_outlined, item.business, 'place')",
      '_Fact(Icons.storefront_outlined, business)',
      'CircleAvatar(child: Text(initialOf(workspace.name)))',
    ]) {
      expect(_strangeIcon.hasMatch(planted), isTrue, reason: planted);
    }
    expect(_strangeIcon.hasMatch('Icon(Icons.storefront_outlined), title: Text(l10n.kind)'), isFalse);
  });
}
