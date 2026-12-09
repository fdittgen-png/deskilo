// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 — the people, rooms, bookings and bills a visitor explores.
//
// One cast, consistent across every screen: the person whose booking is
// on the plan is the person on the invoice and the person whose request
// is waiting for a decision. Small on purpose — five people and a
// handful of records tell a story; two hundred tell none — and every
// value is obviously fictional, so a screenshot is safe to publish.
//
// Everything is placed relative to [DemoFixture.seededAt], never to a
// literal date. The demo's "today" is fixed on one day (13 May 2026, see
// fixture_clock.dart) whatever the real date, so the story always has a
// booking for today; the Demo bar names that date (ADR 0028, #3601).
//
// #4718 -- the dataset is split by what it seeds: the cast, the people and their profiles, the plan and its
// bookings, the decision and the bills, and the fixture's own check live in dataset/; this file names them all.
export 'dataset/demo_cast.dart';
export 'dataset/demo_events_money_seed.dart';
export 'dataset/demo_fixture_check.dart';
export 'dataset/demo_plan_seed.dart';
