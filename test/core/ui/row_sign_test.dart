// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sign that leads a row of settings: in Me it stands in a tinted square, as every sign there does; on a page of a
// business the same row keeps the plain icon.
import 'package:deskilo/core/ui/me_kit/me_face.dart';
import 'package:deskilo/core/ui/row_sign.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_kit/me_host.dart';

void main() {
  for (final inMe in const [true, false]) {
    testWidgets(inMe ? 'in Me it is a face' : 'in a business it is an icon', (tester) async {
      await pumpInMe(
        tester,
        inMe: inMe,
        meList(const [ListTile(leading: RowSign(Icons.language), title: Text('Language'))]),
      );
      expect(find.byIcon(Icons.language), findsOneWidget);
      expect(find.byType(MeFace), inMe ? findsOneWidget : findsNothing);
    });
  }
}
