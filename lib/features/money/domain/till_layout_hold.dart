// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 (part B) -- a layout change never reaches an open sale. Each device holds the layout its till shows: the first one it meets is
// taken as it is; a layout published later is shown only once the owner of the device asks for it, and that is offered only while no
// sale is open (the basket empty). Pure: the screen says what is published and whether a sale is open.
import 'till_layout.dart';

/// What a device holds for one till: whether a layout was taken yet, and which (null: the generated keys).
class TillLayoutHold {
  const TillLayoutHold({this.taken = false, this.layout});

  final bool taken;
  final TillLayout? layout;
}

/// What the till shows: the layout, and whether the newer published one is offered.
typedef TillLayoutShown = ({TillLayout? layout, bool offerNew});

/// Whether [a] and [b] are the same published layout (both none, or the same version of the same name).
bool sameTillLayout(TillLayout? a, TillLayout? b) =>
    a == null ? b == null : b != null && a.version == b.version && a.name == b.name;

/// The layout [hold] shows against [published], the newest published one, while a sale is open or not ([saleOpen]).
TillLayoutShown tillLayoutShown(TillLayoutHold hold, TillLayout? published, {required bool saleOpen}) {
  if (!hold.taken) return (layout: published, offerNew: false);
  if (sameTillLayout(hold.layout, published)) return (layout: hold.layout, offerNew: false);
  return (layout: hold.layout, offerNew: !saleOpen);
}
