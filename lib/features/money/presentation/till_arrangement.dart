// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the parts of the till share its room: the keys, the lines of the basket and the payment. The payment is always in
// sight: in the bar at the bottom of a phone, in the basket beside the keys of a larger window, or in a layout that is
// itself whole in sight.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/adaptive/window_class.dart';
import '../domain/till_layout.dart' show TillWidgetKind;
import '../domain/till_pay_place.dart';
import '../domain/till_tool_room.dart' show TillRoom;
import 'till_basket.dart' show TillBasketPart, tillBarShare;
import 'till_selection.dart' show tillLaidOutProvider;

/// The keys take two parts of a tall phone's height and the basket three, where the layout keeps the payment.
const int _keysPart = 2, _basketPart = 3;

/// The room the keys have on this device, and the basket that belongs in a cell of the layout.
typedef TillKeysBuilder = Widget Function(TillRoom Function({required bool withBasket}) room, Widget basket);

/// The till's keys, basket and payment in the room of the page.
class TillArrangement extends ConsumerStatefulWidget {
  const TillArrangement({super.key, required this.keys, required this.basket});

  /// Draws the keys.
  final TillKeysBuilder keys;

  /// Draws a part of the basket.
  final Widget Function(TillBasketPart part) basket;

  @override
  ConsumerState<TillArrangement> createState() => _TillArrangementState();
}

class _TillArrangementState extends ConsumerState<TillArrangement> {
  /// The keys keep what they hold (the page, the scan field and its keyboard) wherever they stand.
  final _keysPlace = GlobalKey();

  /// The height of the till without a keyboard, and the window it was seen in.
  double? _height;
  Size? _window;

  /// The height the till has while no keyboard is open, though one may be open now: what stands where is decided by it,
  /// so nothing moves to another place as the keyboard comes and goes.
  double _steadyHeight(BuildContext context, double now) {
    final window = MediaQuery.sizeOf(context);
    final view = View.of(context);
    final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
    if (keyboard <= 0) {
      _height = now;
    } else if (_window != window || _height == null) {
      _height = now + keyboard;
    }
    _window = window;
    return _height!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final window = MediaQuery.sizeOf(context);
      final phone = tillOnPhone(width: window.width, height: window.height);
      final beside = WindowClass.ofWidth(box.maxWidth).atLeast(WindowClass.medium);
      final height = _steadyHeight(context, box.maxHeight);
      return ValueListenableBuilder<TillInSight>(
        valueListenable: ref.read(tillLaidOutProvider),
        builder: (context, laid, _) {
          TillRoom room({required bool withBasket}) => withBasket
              ? (width: box.maxWidth, height: height)
              : beside
              ? (width: box.maxWidth * 3 / 5, height: height)
              : (width: box.maxWidth, height: height * _keysPart / (_keysPart + _basketPart));
          final keys = KeyedSubtree(
            key: _keysPlace,
            child: widget.keys(room, widget.basket(laid.paysInBar ? TillBasketPart.lines : TillBasketPart.whole)),
          );
          final bar = ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * tillBarShare),
            child: widget.basket(TillBasketPart.payment),
          );
          return _placed(laid, keys, bar, phone: phone, beside: beside);
        },
      );
    },
  );

  /// The [keys], the lines and the [bar] of the payment, each in its place: [beside] each other in a larger window, over
  /// each other on a phone held upright.
  Widget _placed(TillInSight laid, Widget keys, Widget bar, {required bool phone, required bool beside}) {
    const line = Divider(height: 1);
    if (laid.has(TillWidgetKind.basket)) {
      // one basket, in its cell; its payment under the grid where the layout is not whole in sight
      return laid.paysInBar ? _over([Expanded(child: keys), line, bar]) : keys;
    }
    if (beside) {
      return Row(
        // the keys begin at the top beside the basket, however few rows they have
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: keys),
          const VerticalDivider(width: 1),
          Expanded(flex: 2, child: widget.basket(TillBasketPart.whole)),
        ],
      );
    }
    if (!phone || !laid.paysInBar) {
      return _over([Expanded(flex: _keysPart, child: keys), line, Expanded(flex: _basketPart, child: widget.basket(TillBasketPart.whole))]);
    }
    // the payment first takes what it needs, the keys and the lines share the rest; a page that explains why it has no key
    // gets the larger part, so that both its buttons are in sight
    final (keysPart, linesPart) = laid.emptyPage ? (3, 2) : (1, 1);
    return _over([Expanded(flex: keysPart, child: keys), line, Expanded(flex: linesPart, child: widget.basket(TillBasketPart.lines)), line, bar]);
  }

  /// [parts] over each other, over the whole width.
  Widget _over(List<Widget> parts) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts);
}
