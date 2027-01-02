// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import '../../../core/i18n/format_prefs.dart';
import '../../../core/phone/phone_entry.dart';
import 'left_business.dart';
import 'personal_info.dart';
import 'privacy_notice.dart';
import 'profile.dart';
import 'rights_request.dart';

/// Pure-Dart profile boundary (#223). Implemented by Supabase in data/,
/// faked in tests — presentation never sees supabase_flutter types.
abstract class ProfileRepository {
  /// My own profile row, or null when signed out.
  Future<Profile?> fetchMyProfile();

  /// Profiles of [userIds] (auth.users ids) as members of [workspaceId]
  /// — the #224 directory read. #1833: a purpose projection, not the
  /// row (`member_profiles`, 0319): a space mate gets the community
  /// fields; the identity documents print only reaches holders of
  /// `viewPersonalData`/`issueInvoices` in that space, and the person
  /// themselves. Ids the caller may not read are absent.
  Future<List<Profile>> fetchProfiles(
    String workspaceId,
    List<String> userIds,
  );

  /// Writes my WhatsApp number, already normalized by
  /// [normalizeWhatsapp]; '' clears it. Throws [StateError] signed out.
  /// #3650 — [number]'s validated international form and what was typed;
  /// an empty [number] clears it. A number without a validated form is
  /// never saved: the form refuses it first.
  Future<void> updateWhatsapp(PhoneEntry number);

  /// Writes my preferred DOCUMENT language (0098, #496); '' clears it.
  Future<void> setPreferredLocale(String locale);

  /// #711 — numbers, dates, clock and zone preferences.
  Future<void> setFormatPrefs(FormatPrefs prefs);

  /// Writes my status line (#231), already trimmed + hard-capped by
  /// [normalizeStatusText]; '' clears it. Throws [StateError] signed
  /// out.
  Future<void> updateStatusText(String statusText);


  /// #886 — the whole structured identity in one write (the form saves
  /// every field together, so a half-saved address cannot exist).
  Future<void> updatePersonalInfo(PersonalInfo info);

  /// Everything printed about this member as the CUSTOMER of an
  /// invoice, in ONE write: the postal address (0060, '' clears it), the
  /// address country an EN 16931 invoice needs (BT-55, '' falls back to
  /// the workspace's) and the VAT id of a business member (BT-48, '' =
  /// none). Self-only.
  ///
  /// One write for the same reason [updatePersonalInfo] is one: the form
  /// saves them together, and they are one block on the document. As two
  /// calls, a failure on the second billed the member at their new
  /// address under their old VAT identity (#1532).
  Future<void> updateInvoiceIdentity({
    required String address,
    required String countryCode,
    required String vatId,
  });

  /// Foreground heartbeat: stamps my `last_seen_at` via the self-scoped
  /// `touch_last_seen` RPC (0028).
  Future<void> touchLastSeen();

  /// #751 — record the acceptance of the privacy policy [version] on the
  /// account (server timestamp).
  Future<void> acceptPrivacyPolicy(String version);

  /// #1914 (0329) — the notices that apply to me (RPC
  /// `current_privacy_notice`): the installation's, [workspaceId]'s own
  /// when I am a member, and the versions I acknowledged.
  Future<PrivacyNotices> fetchPrivacyNotices(String? workspaceId);

  /// #1915 (0327) — files a rights request with the space's controller.
  /// [clientRequestId] makes a retried submission return the same request.
  Future<RightsRequest> submitRightsRequest({
    required String workspaceId,
    required String kind,
    required String details,
    required String clientRequestId,
  });

  /// #1915 — my requests, in every space, newest first.
  Future<List<RightsRequest>> fetchMyRightsRequests();

  /// The businesses I have left and have not had erased; none on a server that does not answer this yet.
  Future<List<LeftBusiness>> fetchMyLeftBusinesses();

  /// #1915 — what erasing my membership of [workspaceId] would do.
  Future<ErasurePreview> previewMyErasure(String workspaceId);

  /// #3278 (0668) — my own birthday; null clears it. Read only by me, by
  /// `viewPersonalData` and `managePrivacy` holders of a space I share.
  Future<void> updateBirthday(DateTime? birthday);

  /// #3278 (0327) — the requests addressed to [workspaceId]'s controller,
  /// newest first. Refused by the server for anyone who is not its rights
  /// controller (an owner, `viewPersonalData` or `managePrivacy`).
  Future<List<RightsRequest>> fetchWorkspaceRightsRequests(String workspaceId);

  /// #3278 — the controller records a request received elsewhere.
  Future<RightsRequest> recordRightsRequest({
    required String workspaceId,
    required String memberId,
    required String kind,
    required String details,
    required DateTime receivedAt,
  });

  /// #3278 — extends the answer date once, with a reason.
  Future<RightsRequest> extendRightsRequest({
    required String requestId,
    required String reason,
  });

  /// #3278 — closes a request: completed with an [outcome] manifest, or
  /// refused with a [refusalReason] of at least ten characters.
  Future<RightsRequest> completeRightsRequest({
    required String requestId,
    Map<String, Object?> outcome = const {},
    String? refusalReason,
  });

  /// #3278 (0666) — records a privacy incident; returns how many holders
  /// of `managePrivacy` it told. The same [requestId] records one and tells once.
  Future<int> recordPrivacyIncident({
    required String workspaceId,
    required String kind,
    required String note,
    required String requestId,
  });

  /// #1914 — acknowledges the CURRENT notice of a space I belong to.
  Future<void> acknowledgeWorkspaceNotice(String workspaceId, String version);

  /// Uploads my profile photo to the private `avatars` bucket (0038) and
  /// records its path on my profile row. Throws [StateError] signed out.
  Future<void> setAvatar({
    required Uint8List bytes,
    required String contentType,
  });

  /// Removes my profile photo (storage object + the path column); a no-op
  /// when none is set. Throws [StateError] signed out.
  Future<void> clearAvatar();

  /// Bytes of the photo stored at [avatarPath] (`Profile.avatarPath`), or
  /// null when it is missing or not readable. RLS grants it to its owner and
  /// co-workspace members (0038).
  Future<Uint8List?> fetchAvatarBytes(String avatarPath);
}
