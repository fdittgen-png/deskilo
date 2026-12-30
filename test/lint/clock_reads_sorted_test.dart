// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A test business can stand on a date its owner chose. A function that asks the server for the time would show such a
// business the real date in the middle of its chosen one, so each such function is sorted: its time is that of the
// business (and a later branch moves it to `business_now`), or it is real time on purpose. A new or restated function
// sorts itself: it asks `public.business_now(<business>)`, or says `-- real time: <reason>` on the line that asks.
//
// Read are the functions as they stand after every migration (supabase/schema/functions). The numbers on the lists only fall.
import 'package:flutter_test/flutter_test.dart';

import 'clock_reads.dart';
import 'lint_sources.dart';

/// Where the functions stand, one file per name.
const _folder = 'supabase/schema/functions';

/// The most the lists may hold together: reads of the business by branch, and reads that stay real. A line may move or
/// go, never come in. Lower a number whenever the lists have become shorter; higher needs a reason beside it.
const _most = (branch2: 129, branch4: 329, real: 705, stampsOfABusiness: 52, stamps: 188);

/// What to do about an unsorted read, in one sentence.
const _whatToWrite = 'write public.business_now(<business>) instead of now(), or say on that line why the real time is '
    'meant: -- real time: <reason>';

/// What to do about an unsorted reader of a system stamp, in one sentence.
const _whatToRead = 'created_datetime and modified_datetime are evidence and always real: read the column with the date of '
    'the business, or say on that line why the evidence is meant: -- real time: <reason>';

void main() {
  test('every way of asking the server for the time is counted, a comment and the time of a business are not', () {
    expect(clockReads('v := now(); w := NOW( ) - x; at := clock_timestamp();\nif a > current_date then'), 4);
    expect(clockReads('create function f(p_at timestamptz default now())'), 1);
    expect(clockReads("v := 'now'::timestamptz; v := transaction_timestamp(); v := localtimestamp;"), 3);
    expect(clockReads('-- now() is wrong here\n/* now()\n now() */ v := public.business_now(p_workspace_id);'), 0);
    expect(clockReads('v_until := now() + v_ten; -- real time: a lease of the server'), 0);
    expect(clockReads('v_until := now() + v_ten; -- real time:'), 1, reason: 'without a reason nothing is sorted');
    expect(clockReads('-- real time: a lease\nv_until := now();'), 1, reason: 'the reason stands on the line that asks');
  });

  test('a new function, one read more and a list that is too long are each found', () {
    final result = compareClocks({'new_one': 1, 'grown': 3, 'same': 2, 'fallen': 1}, {'grown': 2, 'same': 2, 'fallen': 2, 'gone': 1});
    expect(result.unsorted, ['grown: 3, sorted 2', 'new_one: 1, sorted 0']);
    expect(result.won, ['fallen: 1 left of 2', 'gone: 0 left of 1']);
  });

  final files = {
    for (final f in sqlFiles(_folder)) f.uri.pathSegments.last.replaceAll('.sql', ''): f.readAsStringSync(),
  };

  test('each function that asks for the time is sorted: time of the business, real, or both', () {
    expect(files.length, greaterThan(1000), reason: 'the functions are read from $_folder');
    final found = {for (final e in files.entries) if (clockReads(e.value) case final n when n > 0) e.key: n};
    final sorted = sortedClocks();
    final result = compareClocks(found, {for (final e in sorted.entries) e.key: e.value.business + e.value.real});
    expect(result.unsorted, isEmpty, reason: _whatToWrite);
    expect(result.won, isEmpty, reason: 'fewer than before: lower the number of these in $clockListFolder, or take the line out');
    int sum(Iterable<int> of) => of.fold(0, (a, b) => a + b);
    expect(sum(sorted.values.where((c) => c.branch == 2).map((c) => c.business)), lessThanOrEqualTo(_most.branch2));
    expect(sum(sorted.values.where((c) => c.branch == 4).map((c) => c.business)), lessThanOrEqualTo(_most.branch4));
    expect(sum(sorted.values.map((c) => c.real)), lessThanOrEqualTo(_most.real), reason: _whatToWrite);
  });

  test('each reader of a system stamp is on the list of its own', () {
    final found = {for (final e in files.entries) if (stampReads(e.value) case final n when n > 0) e.key: n};
    final sorted = sortedStamps();
    final result = compareClocks(found, {for (final e in sorted.entries) e.key: e.value.$1});
    expect(result.unsorted, isEmpty, reason: _whatToRead);
    expect(result.won, isEmpty, reason: 'fewer than before: lower the number in $clockListFolder/system_stamps.txt, or take the line out');
    expect(sorted.values.where((s) => s.$2 != null).length, lessThanOrEqualTo(_most.stampsOfABusiness));
    expect(sorted.length, lessThanOrEqualTo(_most.stamps), reason: _whatToRead);
  });
}
