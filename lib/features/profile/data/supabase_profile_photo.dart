// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The profile photo is a Storage object and the `profiles.avatar_path`
// column that names it: two calls, never one transaction. The writes follow
// [MediaReferenceSteps], so a failure half-way leaves the person with the
// photo the column still names:
//
//   * set uploads to a NEW path under the person's folder, moves the column
//     to it, then removes the object the column named before;
//   * clear empties the column first, then removes the object;
//   * a reader downloads the object the column names, never a fixed path.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/media_reference_steps.dart';
import '../../../core/data/server_names.dart';
import '../../../core/ids/request_id.dart';
import '../domain/profile_photo_limits.dart';

/// The private bucket of profile photos (0038): the first folder of an
/// object's name is its owner's user id.
const _bucket = 'avatars';

/// The photo writes of the signed-in person [userId].
class SupabaseProfilePhoto {
  SupabaseProfilePhoto(this._client, this.userId, {String Function()? newId})
      : _newId = newId ?? newRequestId;

  final SupabaseClient _client;
  final String userId;
  final String Function() _newId;

  /// The object path a new upload goes to: inside the owner's folder, which
  /// is all the bucket's policy requires, and never the path of the photo
  /// it replaces.
  String _candidate() => '$userId/avatar-${_newId()}';

  Future<String?> _currentPath() async {
    final row = await _client
        .from(ServerTable.profiles)
        .select('avatar_path')
        .eq('id', userId)
        .maybeSingle();
    final path = row?['avatar_path'] as String?;
    return path == null || path.isEmpty ? null : path;
  }

  MediaReferenceSteps _steps({Uint8List? bytes, String? contentType}) =>
      MediaReferenceSteps(
        area: 'profile',
        upload: (path) async {
          try {
            await _client.storage.from(_bucket).uploadBinary(
                  path,
                  bytes!,
                  fileOptions: FileOptions(contentType: contentType),
                );
          } on StorageException catch (e, st) {
            // The bucket's own refusal: too large (413) or a type it does
            // not accept (415) reads like the check made before the upload.
            if (e.statusCode == '413' || e.statusCode == '415') {
              Error.throwWithStackTrace(const ProfilePhotoRefused(), st);
            }
            rethrow;
          }
        },
        publish: (path) => _client
            .from(ServerTable.profiles)
            .update({'avatar_path': path}).eq('id', userId),
        remove: (path) => _client.storage.from(_bucket).remove([path]),
      );

  /// Uploads [bytes] as the new photo and retires the one it replaces.
  Future<void> set({
    required Uint8List bytes,
    required String contentType,
  }) async {
    final previous = await _currentPath();
    await _steps(bytes: bytes, contentType: contentType)
        .replace(candidate: _candidate(), previous: previous);
  }

  /// Empties the column, then removes the photo it named.
  Future<void> clear() async {
    final previous = await _currentPath();
    await _steps().clear(previous: previous);
  }

  /// The bytes of the object at [avatarPath], or null when it is missing or
  /// not readable.
  static Future<Uint8List?> download(
    SupabaseClient client,
    String avatarPath,
  ) =>
      client.storage.from(_bucket).download(avatarPath);
}
