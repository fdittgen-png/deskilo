// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A shelf of books that records how a book is added and shows it to the next
// person: a whole host of both packages, without a router or state management.
// Read shelf.dart first; it says who serves which port.

import 'package:flutter/widgets.dart';

import 'shelf.dart';
import 'shelf_app.dart';

/// Starts the example.
void main() => runApp(ShelfApp(shelf: Shelf()));
