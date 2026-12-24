// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a role walk is made of: who walks, in which windows, and the two kinds of row a role's table holds (a surface that
// is opened, read and left, and a write that is saved and read back). The kit runs them.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:flutter/widgets.dart';

import 'role_walk_kit.dart' show RoleApp;

/// The windows every walk runs in: a small and a common phone, a tablet held upright, a laptop and a wide screen.
const walkSizes = [Size(320, 568), Size(390, 844), Size(768, 1024), Size(1366, 768), Size(1920, 1080)];

/// The sizes of a surface that only the desk layout offers.
const deskSizes = [Size(1366, 768), Size(1920, 1080)];

/// The one window of a write that starts from the desk's own controls.
const laptopOnly = [Size(1366, 768)];

/// How a size is written in a test name and in the coverage record.
String sizeName(Size s) => '${s.width.toInt()}x${s.height.toInt()}';

/// Who walks: a Demo person in one of the Demo's businesses, signed in or not.
typedef Walker = ({DemoPersona persona, String space, bool signedIn});

/// One surface a role opens, what it must show there and how it is left.
///
/// A control is named by its key. Several keys separated by `|` name the same control in different layouts (a table row
/// on the desk is a card on a phone); the first one on screen is used. `text:` names a control by its words, for the
/// platform's own pickers, which have no keys, `entry:` an entry of a calendar by its id, and a leading `?` one that only
/// some layouts need, and `row>control` one inside the row of that key.
class SurfaceWalk {
  /// A walk of the manifest row [row], opened from [page] by [taps].
  const SurfaceWalk(
    this.name, {
    required this.row,
    required this.page,
    required this.taps,
    required this.facts,
    required this.last,
    required this.leave,
    this.type = const {},
    this.store,
    this.sizes = walkSizes,
    this.sizesReason,
    this.missing,
    this.beside,
  });

  /// What the test is called, after the role.
  final String name;

  /// The key of the launch site in test/fixtures/surface_manifest.json.
  final String row;

  /// The page the walk starts on.
  final String page;

  /// The controls tapped in order; the last tap opens the surface.
  final List<String> taps;

  /// What the surface must show, read from the running session: words, `line:` and
  /// words that stand alone (a number any longer text could hold by chance), or `key:` and the key of a control.
  final Future<List<String>> Function(RoleApp app) facts;

  /// The last action of the surface: it must be reachable and nothing may cover it.
  final String last;

  /// The control that leaves the surface without saving.
  final String leave;

  /// What is typed before leaving, by field: a draft thrown away proves more than an untouched form.
  final Map<String, String> type;

  /// The records this surface could write, as text; compared before and after.
  final Future<List<String>> Function(RoleApp app)? store;

  /// The sizes at which the page offers this surface.
  final List<Size> sizes;

  /// Why [sizes] is not every size.
  final String? sizesReason;

  /// What the surface should show and does not, in plain words: kept in the coverage record until the page says it.
  final String? missing;

  /// The key of the panel a record opens in beside its table: such a walk opens no window over the page.
  final String? beside;
}

/// One write a role makes: saved once, then opened again from another place.
class SurfaceWrite {
  /// A write made on [page] through [open] and read back on [secondPage] through [reopen].
  const SurfaceWrite(
    this.name, {
    required this.page,
    required this.open,
    required this.save,
    required this.store,
    required this.listed,
    required this.secondPage,
    required this.reopen,
    required this.detail,
    this.type = const {},
    this.added = 1,
    this.sizes = const [Size(390, 844), Size(1366, 768)],
  });

  /// What the test is called, after the role.
  final String name;

  /// The page and the controls that open the form.
  final String page;
  final List<String> open;

  /// What is typed, and the control that saves it.
  final Map<String, String> type;
  final String save;

  /// The records of this kind, one text each, starting with the record's id.
  final Future<List<String>> Function(RoleApp app) store;

  /// How many records the save adds: none when it changes one.
  final int added;

  /// The windows it is made in.
  final List<Size> sizes;

  /// What the list on [page] says of the record once saved.
  final List<String> listed;

  /// The other place the record is opened from; `{id}` in a control stands for the id of the saved record.
  final String secondPage;
  final List<String> reopen;

  /// What the record says once opened there.
  final List<String> detail;
}
