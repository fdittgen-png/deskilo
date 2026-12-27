// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The logo of the first business of the Demo: a table under a lamp. The other businesses stand there with their letters, so
// both ways to an icon are seen side by side.
import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../data/workspace_repository.dart';
import 'demo_flags.dart';

/// The picture as a business stores it: a small square PNG.
@visibleForTesting
final Uint8List demoLogoPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAIAAABt+uBvAAAA10lEQVR42u3awQ2AIAwF0G7gYo7gGE7nbkYXUA8qUuSRf4e8cCgt'
    'MYyTXCQQAAIECBAgQIAACSBAgAABAgQIkAACBKhXoHWZAR2gnKV3oAuaJEyRX6euUTShU9EoWtGpZQQoH9BtnSpGgAAB+hXQQ53v'
    'jdwgQIAAdQakkgbkNa8fpKOoJ22qYS4GCBAgQIAQFAHaGlyAAAECBAgQIEBlCsUXz5Rqa0CAAAECBAgQIECAAAECBAgQIECAAAEC'
    'lA/I5wVAAggQIECAAAECJIAAAQIECBCgDrIDOP6ho9fNcbcAAAAASUVORK5CYII=',
);

/// The first business with its logo. The features a fresh space keeps off are on in the Demo.
FakeWorkspaceRepository demoHomeBusiness() =>
    FakeWorkspaceRepository.withWorkspace(featureFlags: demoFeatureFlags)..emblems['ws-1'] = demoLogoPng;
