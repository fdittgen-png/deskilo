// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app sets up and checks a server only with the bundle made for this very version of the app.
import 'dart:convert';

import 'package:deskilo/core/instance/instance_bundle.dart';
import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/core/instance/schema_compatibility.dart';
import 'package:deskilo_asset_gzip/deskilo_asset_gzip.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';

/// The packed bundle whose newest migration has the number [newest].
List<int> _packed(int newest) => gzipDeterministic(
  utf8.encode(
    jsonEncode({
      'schema': [
        {'name': '0001_first.sql', 'sql': 'select 1;'},
        {'name': '${newest}_newest.sql', 'sql': 'select 2;'},
      ],
      'functions': <Object>[],
    }),
  ),
);

/// Lets the app find [bytes] where its build puts the bundle.
void _carry(List<int> bytes) {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  // Beside the channel's own answer, never in its place: that one is the test framework's reader of assets, and taking it away
  // leaves every later file of the same test process waiting for its fonts.
  addTearDown(() => messenger.allMessagesHandler = null);
  Future<ByteData?>? answer(String channel, MessageHandler? usual, ByteData? message) {
    if (channel != 'flutter/assets') return usual?.call(message);
    final path = utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes));
    return Future.value(path == InstanceBundle.assetPath ? ByteData.sublistView(Uint8List.fromList(bytes)) : null);
  }

  messenger.allMessagesHandler = answer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());
  Future<InstanceBundle> load() => container.read(instanceBundleLoaderProvider)();

  test('the bundle of this version is used', () async {
    _carry(_packed(requiredSchemaVersion));
    expect((await load()).schemaVersion, '$requiredSchemaVersion');
  });

  for (final (what, number) in [('an older', requiredSchemaVersion - 1), ('a newer', requiredSchemaVersion + 1)]) {
    test('the bundle of $what version is refused, for the set-up and for the check', () async {
      _carry(_packed(number));
      final refused = throwsA(
        isA<InstanceBundleUnusable>().having((e) => '$e', 'both numbers', allOf(contains('$number'), contains('$requiredSchemaVersion'))),
      );
      await expectLater(load(), refused);
      await expectLater(container.read(instanceDoctorRunnerProvider)(FakeSupabaseManagement(), 'ref'), refused);
    });
  }

  test('the small file of the repository is never read as a bundle', () async {
    _carry(utf8.encode(instanceBundlePlaceholder));
    await expectLater(load(), throwsA(isA<InstanceBundleUnusable>()));
  });
}
