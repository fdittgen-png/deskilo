// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page opened from Master data says so: its trail and the marked entry of
// the menu are Master data's, or those of an entry of its own, never the
// settings.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no kind of master data is filed under the settings', () {
    expect({
      for (final kind in MasterDataKind.values)
        if (placeOf(Uri.parse(kind.route).path) == 'drawer-settings') kind.route,
    }, isEmpty);
  });
}
