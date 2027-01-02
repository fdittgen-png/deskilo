// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever shares a text learns what became of it: shared, closed by the person, or not possible on this device.
import 'package:deskilo/core/share/text_sharer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

/// The platform half of share_plus, answering what a test decides.
class _FakeSharePlatform extends SharePlatform {
  ShareResultStatus status = ShareResultStatus.success;
  Exception? refusal;
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    if (refusal case final error?) throw error;
    return ShareResult('raw', status);
  }
}

void main() {
  final platform = _FakeSharePlatform();
  late ProviderContainer container;

  setUpAll(() => SharePlatform.instance = platform);

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  /// What sharing a text answers when the platform answers [status], or fails with [refusal].
  Future<TextShareOutcome> share({ShareResultStatus status = ShareResultStatus.success, Exception? refusal}) {
    platform
      ..status = status
      ..refusal = refusal;
    return container.read(textSharingProvider)('come and work here');
  }

  test('a text that went out is shared, also where the platform does not say where to', () async {
    expect(await share(), TextShareOutcome.shared);
    expect(await share(status: ShareResultStatus.unavailable), TextShareOutcome.shared);
    expect(platform.calls.last.text, 'come and work here');
  });

  test('a share window the person closed is closed', () async {
    expect(await share(status: ShareResultStatus.dismissed), TextShareOutcome.closed);
  });

  test('a device with no way to share answers so, and no mail program is opened in its place', () async {
    expect(await share(refusal: Exception('Navigator.canShare() is false')), TextShareOutcome.notPossible);
    expect(platform.calls.last.mailToFallbackEnabled, isFalse);
  });
}
