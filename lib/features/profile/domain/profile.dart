// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import '../../../core/i18n/format_prefs.dart';
import '../../../core/phone/phone_entry.dart';
import 'personal_info.dart';

/// Rules for the self-set status line (#231). The cap is enforced three
/// times with this single constant: the editor's `maxLength`, the
/// [normalizeStatusText] hard cap, and the 0029 column check
/// (`char_length(status_text) <= 40`) — cross-pinned by test.
abstract final class StatusTextRules {
  static const int maxLength = 40;
}

/// A `profiles` row (0001, extended by 0028 with WhatsApp + presence,
/// #223, and by 0029 with the status line, #231). Cross-workspace: one
/// profile per auth user. Another person's profile arrives as a purpose
/// projection (#1833, `profile_projection.dart`): fields outside the
/// purposes granted stay empty.
class Profile implements SystemStamped {
  const Profile({
    required this.id,
    this.personId,
    this.displayName = '',
    this.whatsapp = '',
    this.whatsappTyped = '',
    this.statusText = '',
    this.address = '',
    this.countryCode = '',
    this.vatId = '',
    this.lastSeenAt,
    this.neverSeen = false,
    this.birthday,
    this.avatarPath,
    this.preferredLocale = '',
    this.formatPrefs = FormatPrefs.defaults,
    this.privacyAcceptedVersion,
    this.privacyAcceptedAt,
    this.identity = PersonalInfo.empty,
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  /// auth.users id (uuid).
  final String id;

  /// Stable directory identity; independent of the login credential (#1791).
  final String? personId;

  final String displayName;

  /// Opt-in WhatsApp number in wire shape `+<digits>`; '' = not shared
  /// (mirrors the display_name not-null-empty convention). #3650 — read
  /// as an international number through [whatsappEntry]: one stored before
  /// numbers were checked may not be valid, and then opens nothing.
  final String whatsapp;

  /// #3650 — the WhatsApp number as its owner typed it ('' for one stored
  /// before numbers were checked).
  final String whatsappTyped;

  /// Self-set status line shown in the member directory (#231/#232),
  /// e.g. "In a call · back at 14:00"; '' = no status. At most
  /// [StatusTextRules.maxLength] characters (0029 column check).
  final String statusText;

  /// Postal address (0060): printed on invoices; self-edited.
  final String address;

  /// ISO 3166-1 alpha-2 country of the postal address (0069). Mandatory
  /// on an EN 16931 e-invoice (BT-55); '' = not set, and the invoice then
  /// snapshots the workspace's own country.
  final String countryCode;

  /// The member's VAT identification number (BT-48), for members who
  /// invoice as a business; '' = none (a private member has none).
  final String vatId;

  /// Last foreground heartbeat (UTC); null until the first beat.
  final DateTime? lastSeenAt;

  /// Whether the server knows that this person never signed in; false also when it says nothing of it.
  final bool neverSeen;

  /// #3278 (0668) — the calendar day of the person's birthday, a date with no
  /// time. Read only by the person, `viewPersonalData` and `managePrivacy`
  /// holders of a shared space (never by an invoicing clerk).
  final DateTime? birthday;

  /// Storage path of the member's photo in the private `avatars` bucket
  /// (`<user_id>/avatar`, 0038); null = no photo, the initial avatar shows.
  final String? avatarPath;

  /// The member's preferred DOCUMENT language (0098, #496): reports and
  /// letters print in it; '' = unset → the workspace language chain.
  final String preferredLocale;

  /// How this member reads numbers, dates, the clock and the zone (#711).
  final FormatPrefs formatPrefs;

  /// #751 — the consent on the account: the policy version accepted and
  /// when (server clock). Null = never accepted.
  final String? privacyAcceptedVersion;
  final DateTime? privacyAcceptedAt;

  /// #886 — the structured identity documents print: name, company,
  /// postal address, phone, e-mail, legal ids. Read from the same row;
  /// [countryCode] and [vatId] are mirrored in it (one column each).
  final PersonalInfo identity;

  /// "Prénom NOM", or the display name while the identity is unset.
  String get fullName =>
      identity.fullName.isNotEmpty ? identity.fullName : displayName;

  /// The postal block for documents, or the legacy free-text address
  /// while the structured fields are unset.
  String postalBlock({
    String workspaceCountry = '',
    String? nameAbove,
    String courtesyWord = '',
    String Function(String code)? countryName,
  }) {
    // #910 — the company only leaves the block when it is the line
    // printed above it; [fullName] may be the display name instead.
    final block = identity.postalBlock(
      workspaceCountry: workspaceCountry,
      nameAbove: nameAbove ?? fullName,
      courtesyWord: courtesyWord,
      countryName: countryName,
    );
    return block.isNotEmpty ? block : address;
  }

  bool get hasAvatar => avatarPath != null && avatarPath!.isNotEmpty;

  bool get sharesWhatsapp => whatsapp.isNotEmpty;

  /// #3650 — the stored number read as an international number: it carries
  /// its own country, so nothing is guessed. Its typed form is what the
  /// owner typed, or the stored number for one saved before.
  PhoneEntry get whatsappEntry {
    final read = parsePhone(whatsapp);
    return PhoneEntry(
      typed: whatsappTyped.isNotEmpty ? whatsappTyped : whatsapp,
      e164: read.e164,
      extension: read.extension,
      country: read.country,
      problem: read.problem,
    );
  }

  /// #3650 — a number is shared but cannot be validated: shown, flagged for
  /// its owner to confirm or correct, and it opens nothing.
  bool get whatsappNeedsCorrection =>
      sharesWhatsapp && !whatsappEntry.isValidated;

  /// Chat deep link for the member directory (#224), or null when the
  /// member does not share a number or it is not validated (#3650).
  Uri? get whatsappUri => sharesWhatsapp ? whatsappLink(whatsappEntry) : null;

  bool get hasStatus => statusText.isNotEmpty;

  factory Profile.fromDb(Map<String, dynamic> db) => Profile(
    system: SystemColumns.fromRow(db),
    id: db['id'] as String,
    personId: db['person_id'] as String?,
    displayName: db['display_name'] as String? ?? '',
    whatsapp: db['whatsapp'] as String? ?? '',
    whatsappTyped: db['whatsapp_typed'] as String? ?? '',
    statusText: db['status_text'] as String? ?? '',
    address: db['address'] as String? ?? '',
    countryCode: db['country_code'] as String? ?? '',
    vatId: db['vat_id'] as String? ?? '',
    lastSeenAt: db['last_seen_at'] == null
        ? null
        : DateTime.parse(db['last_seen_at'] as String).toUtc(),
    neverSeen: db['never_seen'] == true,
    birthday: _dateOrNull(db['birthday']),
    avatarPath: db['avatar_path'] as String?,
    preferredLocale: db['preferred_locale'] as String? ?? '',
    privacyAcceptedVersion: db['privacy_accepted_version'] as String?,
    privacyAcceptedAt: db['privacy_accepted_at'] == null
        ? null
        : DateTime.parse(db['privacy_accepted_at'] as String).toUtc(),
    formatPrefs: FormatPrefs.fromDb(db),
    identity: PersonalInfo.fromDb(db),
  );

  Map<String, dynamic> toDb() => {
    ...identity.toDb(),
    'id': id,
    'display_name': displayName,
    'whatsapp': whatsapp,
    'whatsapp_typed': whatsappTyped,
    'status_text': statusText,
    'address': address,
    'country_code': countryCode,
    'vat_id': vatId,
    'last_seen_at': lastSeenAt?.toUtc().toIso8601String(),
    'never_seen': neverSeen,
    'birthday': birthday == null ? null : birthdayWire(birthday!),
    'avatar_path': avatarPath,
    'privacy_accepted_version': privacyAcceptedVersion,
    'privacy_accepted_at': privacyAcceptedAt?.toUtc().toIso8601String(),
  };

  Profile copyWith({
    String? displayName,
    String? whatsapp,
    String? statusText,
    String? address,
    String? countryCode,
    String? vatId,
    DateTime? lastSeenAt,
    String? avatarPath,
    String? preferredLocale,
    FormatPrefs? formatPrefs,
    String? privacyAcceptedVersion,
    DateTime? privacyAcceptedAt,
    PersonalInfo? identity,
  }) => Profile(
    id: id,
    personId: personId,
    displayName: displayName ?? this.displayName,
    whatsapp: whatsapp ?? this.whatsapp, whatsappTyped: whatsappTyped,
    statusText: statusText ?? this.statusText,
    address: address ?? this.address,
    countryCode: countryCode ?? this.countryCode,
    vatId: vatId ?? this.vatId,
    lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    neverSeen: neverSeen && lastSeenAt == null,
    birthday: birthday,
    avatarPath: avatarPath ?? this.avatarPath,
    // copyWith used to DROP these two: a status edit reset the
    // document language. Carried now (#711).
    preferredLocale: preferredLocale ?? this.preferredLocale,
    formatPrefs: formatPrefs ?? this.formatPrefs,
    privacyAcceptedVersion:
        privacyAcceptedVersion ?? this.privacyAcceptedVersion,
    privacyAcceptedAt: privacyAcceptedAt ?? this.privacyAcceptedAt,
    identity: identity ?? this.identity,
  );

  /// #3650 — the same profile with its WhatsApp number: the validated
  /// international form ('' to clear) and what was typed.
  Profile withWhatsapp({required String whatsapp, required String typed}) =>
      Profile(
        system: system,
        id: id,
        personId: personId,
        displayName: displayName,
        whatsapp: whatsapp,
        whatsappTyped: typed,
        statusText: statusText,
        address: address,
        countryCode: countryCode,
        vatId: vatId,
        lastSeenAt: lastSeenAt,
        neverSeen: neverSeen,
        birthday: birthday,
        avatarPath: avatarPath,
        preferredLocale: preferredLocale,
        formatPrefs: formatPrefs,
        privacyAcceptedVersion: privacyAcceptedVersion,
        privacyAcceptedAt: privacyAcceptedAt,
        identity: identity,
      );

  /// #3278 — the same profile with its birthday set, or cleared with null.
  /// A method of its own (not a copyWith parameter) because null is a value
  /// here, and every other copy keeps the birthday it has.
  Profile withBirthday(DateTime? day) => Profile(
    system: system,
    id: id,
    personId: personId,
    displayName: displayName,
    whatsapp: whatsapp,
    whatsappTyped: whatsappTyped,
    statusText: statusText,
    address: address,
    countryCode: countryCode,
    vatId: vatId,
    lastSeenAt: lastSeenAt,
    neverSeen: neverSeen,
    birthday: day,
    avatarPath: avatarPath,
    preferredLocale: preferredLocale,
    formatPrefs: formatPrefs,
    privacyAcceptedVersion: privacyAcceptedVersion,
    privacyAcceptedAt: privacyAcceptedAt,
    identity: identity,
  );
}

/// #3278 — a `date` column as a calendar day (local midnight), or null.
DateTime? _dateOrNull(Object? raw) {
  if (raw is! String || raw.length < 10) return null;
  final d = DateTime.tryParse(raw.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// #3278 — a birthday as the `date` column writes it: `YYYY-MM-DD`.
String birthdayWire(DateTime day) => isoDay(day);

/// #3278 — a birthday the table accepts: not before 1900, not in the future.
bool birthdayPlausible(DateTime day, DateTime today) =>
    !day.isBefore(DateTime(1900)) &&
    !DateTime(day.year, day.month, day.day).isAfter(
      DateTime(today.year, today.month, today.day),
    );

/// Normalizes status-line input to the stored shape (#231): trim, then
/// hard-cap at [StatusTextRules.maxLength]. Blank input normalizes to
/// '' — which clears the status. The cap counts Unicode code points
/// (runes), matching Postgres `char_length` in the 0029 check exactly —
/// the editor's grapheme-based `maxLength` alone would let a 40-emoji
/// status exceed 40 code points and bounce off the column check.
String normalizeStatusText(String input) {
  final trimmed = input.trim();
  if (trimmed.runes.length <= StatusTextRules.maxLength) return trimmed;
  return String.fromCharCodes(
    trimmed.runes.take(StatusTextRules.maxLength),
  ).trim();
}
