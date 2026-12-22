// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What heads an order's default layouts, in one place for the bands, the
// letter and the layout the command line prints. Pure Dart without an import,
// so the command line can compile it.

/// The heading of an order before its number: the kind its data names (`order_kind`), or [fallback] for data that names
/// none (a design previewed on sample data).
String orderHeading(String fallback) =>
    '{% if order_kind != nil and order_kind != "" %}{{ order_kind }}{% else %}$fallback{% endif %}';
