// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The profile-photo editor on the settings surface (0038): choosing an
// image uploads it through the repository and marks the profile; removing
// it clears the photo again.
import 'dart:typed_data';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/open_my_account.dart';
import '../../helpers/which_me.dart';

// A 1×1 transparent PNG — enough for MemoryImage/codec to accept.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Future<void> pumpSettings(
  WidgetTester tester,
  FakeProfileRepository profile, [
  FakeFileDrop? drop,
]) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(profile: profile), newMe(),
        ...?drop?.overrides(),
        filePickerProvider.overrideWithValue(
          (XTypeGroup group) async =>
              XFile.fromData(_png, name: 'me.png', mimeType: 'image/png'),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await openMyAccount(tester); // #1823: My account is in Me
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('choosing a photo uploads it and marks the profile',
      (tester) async {
    final profile = FakeProfileRepository();
    await pumpSettings(tester, profile);

    // No photo yet.
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Tap to add a photo'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    // Uploaded to the fake under a path of its own, named by the profile.
    final path = profile.profiles.single.avatarPath;
    expect(path, startsWith('user-1/'));
    expect(profile.avatarBytes[path], _png);
    expect(find.text('Photo updated'), findsOneWidget);
    expect(find.text('Tap to change'), findsOneWidget);
  });

  testWidgets('removing a photo clears it', (tester) async {
    final profile = FakeProfileRepository(
      profiles: [
        const Profile(
          id: 'user-1',
          displayName: 'Test User',
          avatarPath: 'user-1/avatar',
        ),
      ],
    )..avatarBytes['user-1/avatar'] = _png;
    await pumpSettings(tester, profile);

    expect(find.text('Tap to change'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();

    expect(profile.avatarBytes, isEmpty);
    expect(profile.profiles.single.hasAvatar, isFalse);
    expect(find.text('Photo removed'), findsOneWidget);
  });

  // #3818 — a photo dropped on the row goes where the picked one goes.
  testWidgets('a dropped image is uploaded like a picked one', (tester) async {
    final profile = FakeProfileRepository();
    final drop = FakeFileDrop();
    await pumpSettings(tester, profile, drop);

    drop.drop(
      DroppedItems([FakeDroppedFile('me.png', bytes: _png, mimeType: 'image/png')]),
    );
    await tester.pumpAndSettle();

    expect(profile.avatarBytes[profile.profiles.single.avatarPath], _png);
    expect(find.text('Photo updated'), findsOneWidget);
  });

  testWidgets('a dropped file of another kind is refused, nothing stored', (
    tester,
  ) async {
    final profile = FakeProfileRepository();
    final drop = FakeFileDrop();
    await pumpSettings(tester, profile, drop);

    drop.drop(DroppedItems([FakeDroppedFile('notes.pdf')]));
    await tester.pumpAndSettle();

    expect(find.textContaining('takes .jpg, .jpeg, .png, .webp'), findsOneWidget);
    expect(profile.avatarBytes, isEmpty);
  });

  // #5152 — the photo and the column that names it are two writes; a
  // failure between them keeps the photo the column names.
  group('a photo write that fails half-way', () {
    final earlier = Uint8List.fromList([1, 2, 3]);
    FakeProfileRepository withEarlierPhoto() => FakeProfileRepository(
          profiles: [
            const Profile(
              id: 'user-1',
              displayName: 'Test User',
              avatarPath: 'user-1/avatar',
            ),
          ],
        )..avatarBytes['user-1/avatar'] = earlier;

    testWidgets('a new photo whose column update fails leaves the earlier '
        'one in place', (tester) async {
      final profile = withEarlierPhoto()..avatarColumnFails = true;
      await pumpSettings(tester, profile);

      await tester.tap(find.byKey(const ValueKey('settings-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();

      expect(find.text("Could not update the photo"), findsOneWidget);
      expect(profile.profiles.single.avatarPath, 'user-1/avatar');
      expect(profile.avatarBytes['user-1/avatar'], earlier,
          reason: 'the photo the profile names is still the earlier one');
    });

    testWidgets('a removal whose column update fails keeps the photo and '
        'still announces it', (tester) async {
      final profile = withEarlierPhoto()..avatarColumnFails = true;
      await pumpSettings(tester, profile);

      await tester.tap(find.byKey(const ValueKey('settings-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();

      expect(find.text("Could not update the photo"), findsOneWidget);
      expect(profile.profiles.single.hasAvatar, isTrue);
      expect(profile.avatarBytes['user-1/avatar'], earlier,
          reason: 'the photo the profile still names was not removed');
      expect(find.text('Tap to change'), findsOneWidget);
    });

    testWidgets('a replacement that succeeds retires the earlier file',
        (tester) async {
      final profile = withEarlierPhoto();
      await pumpSettings(tester, profile);

      await tester.tap(find.byKey(const ValueKey('settings-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();

      final path = profile.profiles.single.avatarPath;
      expect(path, isNot('user-1/avatar'));
      expect(profile.avatarBytes.keys, [path],
          reason: 'the earlier file is gone, only the new one is stored');
      expect(profile.avatarBytes[path], _png);
    });
  });
}
