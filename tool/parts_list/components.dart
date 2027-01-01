// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5874 -- the list of parts in the form of CycloneDX 1.6, which the programs that compare such lists read. The same commit
// gives the same bytes: the list carries no time of its own.
import 'dart:convert';

import 'locks.dart';

/// The list for the release [version] built from [commit].
String componentsOf(
  List<Part> parts, {
  required String version,
  required String commit,
}) =>
    '${const JsonEncoder.withIndent(' ').convert({
      'bomFormat': 'CycloneDX',
      'specVersion': '1.6',
      'version': 1,
      'metadata': {
        'component': {
          'type': 'application',
          'bom-ref': 'deskilo',
          'name': 'deskilo',
          'version': version,
          'licenses': [
            {
              'license': {'id': 'AGPL-3.0-or-later'},
            },
          ],
          'properties': [
            {'name': 'deskilo:commit', 'value': commit},
          ],
        },
      },
      'components': [
        for (final part in parts) {
            'type': 'library',
            'bom-ref': '${part.lock}#${part.name}@${part.version}',
            'name': part.name,
            'version': part.version,
            if (part.sha256 != null || part.sha512 != null) 'hashes': [
                if (part.sha256 case final digest?) {'alg': 'SHA-256', 'content': digest},
                if (part.sha512 case final digest?) {'alg': 'SHA-512', 'content': digest},
              ],
            'purl': ?_purl(part),
            'properties': [
              {'name': 'deskilo:lock', 'value': part.lock},
              {'name': 'deskilo:kind', 'value': part.kind.name},
            ],
          },
      ],
    })}\n';

/// The address of [part] among all packages, where there is a kind for it.
String? _purl(Part part) {
  final type = switch (part.kind) {
    PartKind.pub => 'pub',
    PartKind.npm => 'npm',
    PartKind.own || PartKind.sdk || PartKind.jsr || PartKind.firmware => null,
  };
  return type == null
      ? null
      : 'pkg:$type/${part.name.replaceFirst('@', '%40')}@${Uri.encodeComponent(part.version)}';
}
