// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The nested surfaces the resize, language and focus tests share: two tasks, a task over a sheet, a dialog and a sheet,
// each opened from its real page in the running Demo. The generic container has its own tests under test/core/ui; these
// prove that the real forms keep the same promises.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/ui/adaptive/window_class.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'role_walk_kit.dart';

/// The owner of the Demo's house, who may open every surface below.
const nestedWalker = (persona: DemoPersona.owner, space: 'pezenas', signedIn: true);

/// How a surface stands in the window.
enum SurfaceForm {
  /// A task: a sheet on a phone, a dialog on a tablet, a panel at the side from there on.
  task,

  /// A task with long lists: the whole window on a phone, a panel at the side from a tablet on.
  review,

  /// A dialog, centred at every width.
  dialog,

  /// A sheet at the foot of the window at every width.
  sheet,
}

/// One nested surface and the way to it.
class NestedSurface {
  /// The surface [name], opened from [page] by [taps].
  const NestedSurface(this.name, this.page, this.taps, {required this.last, this.form = SurfaceForm.task, this.picker});

  /// What the tests call it.
  final String name;

  /// The page it is opened from, and the controls tapped in order; the last one opens it.
  final String page;
  final List<String> taps;

  /// Its last action.
  final String last;

  /// How it stands in the window.
  final SurfaceForm form;

  /// The control in it that opens a date picker over it, where it has one.
  final String? picker;
}

/// The form of a lease, a task over the sheet of the premises.
const leaseForm = NestedSurface('the form of a lease', '/money/purchases', ['premises-lease-button', 'lease-add'],
    last: 'wizard-next', picker: 'lease-until', form: SurfaceForm.review);

/// The form of a supplier.
const supplierForm = NestedSurface('the form of a supplier', '/money/suppliers', ['supplier-add'], last: 'supplier-save');

/// The form of a service.
const serviceForm = NestedSurface('the form of a service', '/services', ['services-new'], last: 'services-save');

/// The form of a site.
const siteForm = NestedSurface('the form of a site', '/settings/sites', ['records-row-demo-site-studio|site-demo-site-studio'],
    last: 'site-save');

/// The sheet of the leases.
const leaseSheet = NestedSurface('the sheet of the leases', '/money/purchases', ['premises-lease-button'],
    last: 'lease-commitments-demo-lease-premises', form: SurfaceForm.sheet);

/// Every surface of the set.
const nestedSurfaces = [leaseForm, supplierForm, serviceForm, siteForm, leaseSheet];

/// What the tests ask of the running app beyond a walk.
extension NestedSurfaceApp on RoleApp {
  /// Everything in the window on top.
  Finder get top {
    // looked up once: asking for the window again at every element would walk the whole app each time
    final open = window;
    return find.byElementPredicate((e) => e == open);
  }

  /// The text fields of the window on top, in the order they are laid out.
  Finder get fields => find.descendant(of: top, matching: find.byType(EditableText));

  /// What the first field of the window on top holds.
  String get draft => tester.widget<EditableText>(fields.first).controller.text;

  /// Goes to the page of [surface] and opens it.
  Future<void> openSurface(NestedSurface surface) async {
    await go(surface.page);
    for (final t in surface.taps) {
      await tap(t);
    }
    expect(window, isNotNull, reason: '${surface.name} did not open');
  }

  /// Gives the window a new size, as a drag of its edge does.
  Future<void> resize(Size size) async {
    tester.view.physicalSize = size;
    await settle();
    expect(tester.takeException(), isNull, reason: 'the resize to ${sizeName(size)} fails');
  }

  /// Fails unless [last] can be reached and pressed, above a keyboard of height [keyboard].
  Future<void> expectReachable(String last, {double keyboard = 0}) async {
    final target = await reach(last);
    expectPressable(target, last);
    expect(tester.getRect(target).bottom, lessThanOrEqualTo(tester.view.physicalSize.height - keyboard), reason: '"$last" is under the keyboard');
  }

  /// Fails unless the window on top stands as [form] asks at the present width.
  void expectForm(SurfaceForm form) {
    final screen = tester.view.physicalSize;
    if (form == SurfaceForm.task || form == SurfaceForm.review) {
      final wanted = switch (WindowClass.ofWidth(screen.width)) {
        WindowClass.compact => form == SurfaceForm.review ? 'task-page' : 'task-sheet',
        WindowClass.medium => form == SurfaceForm.review ? 'task-side-panel' : 'task-dialog',
        _ => 'task-side-panel',
      };
      for (final key in ['task-sheet', 'task-dialog', 'task-side-panel', 'task-page']) {
        expect(find.descendant(of: top, matching: find.byKey(ValueKey(key))), key == wanted ? findsOneWidget : findsNothing,
            reason: '$key at ${screen.width}');
      }
      return;
    }
    final kind = form == SurfaceForm.dialog ? Dialog : BottomSheet;
    // a dialog's own box fills the window: its material is what the person sees
    final box = tester.getRect(find.descendant(of: find.descendant(of: top, matching: find.byType(kind)), matching: find.byType(Material)).first);
    // the navigation at the side and the Demo's bar above are not part of the room a window has
    final room = tester.getRect(top);
    expect(box.left, greaterThanOrEqualTo(room.left));
    expect(box.right, lessThanOrEqualTo(room.right));
    expect(box.center.dx, moreOrLessEquals(room.center.dx, epsilon: 1));
    form == SurfaceForm.dialog
        ? expect(box.center.dy, moreOrLessEquals(room.center.dy, epsilon: 1))
        : expect(box.bottom, moreOrLessEquals(room.bottom, epsilon: 1));
  }

  /// The place Tab stops at inside the control [name].
  FocusNode stopOf(Finder name) => FocusManager.instance.rootScope.descendants.firstWhere((n) =>
      n.canRequestFocus && !n.skipTraversal && n is! FocusScopeNode && n.context != null && _isIn(n, name));

  /// Whether the focus is on the control [name] or inside it.
  bool focusIn(Finder name) => switch (FocusManager.instance.primaryFocus) {
    final n? => _isIn(n, name),
    null => false,
  };

  /// Whether [node] belongs to the control [name].
  bool _isIn(FocusNode node, Finder name) {
    final control = name.evaluate().first;
    var found = node.context == control;
    node.context?.visitAncestorElements((e) => !(found = found || e == control));
    return found;
  }
}
