// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// The per cent of the part being fetched that has arrived, or null where that is not known. The page tells each change,
/// from the first time somebody asks here.
final ValueListenable<int?> partArrived = _follow(ValueNotifier(null));

ValueNotifier<int?> _follow(ValueNotifier<int?> arrived) {
  web.window.addEventListener(
    'deskilo-part',
    (web.CustomEvent event) {
      final share = event.detail;
      arrived.value = share.isA<JSNumber>() ? (share! as JSNumber).toDartInt : null;
    }.toJS,
  );
  return arrived;
}
