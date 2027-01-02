// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which web address a link to the app is built on, and when there is none.
import 'package:deskilo/core/demo/demo_entry.dart';
import 'package:deskilo/core/instance/instance_builder.dart';
import 'package:deskilo/core/links/web_app_address.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The address the app answers in the page [page] of a browser, or on a device without one.
  Uri? addressOn(String? page, {bool demo = false}) {
    final container = ProviderContainer(
      overrides: [browserPageProvider.overrideWithValue(page == null ? null : Uri.parse(page))],
    );
    addTearDown(container.dispose);
    if (demo) container.read(demoEntryProvider.notifier).enter();
    return container.read(webAppAddressProvider);
  }

  test('in a browser it is the address the person uses, without what follows the page', () {
    expect(addressOn('https://desk.example.org/app/?code=x#/money')?.toString(), 'https://desk.example.org/app/');
    expect(addressOn('http://192.168.1.4:8080')?.toString(), 'http://192.168.1.4:8080/');
  });

  test('a page that is no web address has none', () {
    expect(addressOn('file:///Users/x/index.html'), isNull);
  });

  test('on a device it is the web address the sign-in of the build is set to', () {
    expect(addressOn(null).toString(), InstanceAuthConfig.siteUrl);
  });

  test('the Demo has none: its codes exist nowhere else', () {
    expect(addressOn('https://desk.example.org/', demo: true), isNull);
    expect(addressOn(null, demo: true), isNull);
  });
}
