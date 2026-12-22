// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The country and the region of an address while a form edits it. A region
// belongs to the country it was chosen for: another country never inherits it,
// and it is there again when the person comes back to its own.
import 'installed_postal_layouts.dart';

/// The settled country of an address being edited, with the region chosen for
/// each country it named meanwhile.
class AddressRegionDraft {
  /// Starts from the address as it was read; both are empty for a new one.
  AddressRegionDraft({String country = '', String region = ''})
    : _country = _countryCode(country),
      _regions = {_countryCode(country): regionCode(region)};

  String _country;

  /// The region of each country, by country code; the one read without a
  /// country is under ''.
  final Map<String, String> _regions;

  /// Why the region cannot be saved, in the reader's language; null while
  /// nothing was refused.
  String? problem;

  /// The country the field last came to rest on: a code, a text that names no
  /// country, or ''.
  String get country => _country;

  /// The region of [country], or '' for none.
  String get region => regionOf(_country);

  /// The region the address has in [country]: the one it was read with or
  /// that was chosen there. One read without any country goes to the first
  /// country whose list holds it.
  String regionOf(String country) {
    final code = _countryCode(country);
    final own = _regions[code];
    if (own != null) return own;
    final loose = _regions[''] ?? '';
    final names = postalLayoutOf(code).region?.names ?? const {};
    return names.containsKey(loose) ? loose : '';
  }

  /// The country field came to rest on [country].
  void settle(String country) {
    final code = _countryCode(country);
    if (code == _country) return;
    _country = code;
    problem = null;
  }

  /// The person chose [region] for the settled country.
  void choose(String region) {
    _regions[_country] = regionCode(region);
    problem = null;
  }

  /// [text] as a country code is compared: trimmed, in capitals.
  static String _countryCode(String text) => text.trim().toUpperCase();
}
