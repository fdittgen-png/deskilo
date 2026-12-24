// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

/// A page of the recorder that another of its pages opens. The router knows
/// such a page by this name alone, so the recorder is not fetched before
/// somebody opens it.
abstract interface class RecorderPage implements Widget {}
