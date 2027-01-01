#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #5180 row 3 -- puts the made-up days together: the clock, the people and the three businesses of
# supabase/tests/database/three_businesses.sql, the ways and the comparisons of that test that the days use,
# and after them days.sql. Nothing of that test is written a second time, so a change there is a change here.
#
#   scripts/made_up_days/compose.py SEED STEPS > days_of_SEED.sql
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
TEST = HERE.parents[1] / 'supabase/tests/database/three_businesses.sql'
# what the days take from the test beside its start, in the order it stands there
TAKEN = ('paid', 'bills', 'takes_over', 'pays', 'reads', 'eur', 'ends', 'letter', 'differs', 'on_statement',
         'on_bills', 'journal', 'due', 'orders', 'order_lines', 'invoices_order', 'shelves')


def start_of(test):
    """The test up to its first day: the clock, the ways, the people and the businesses."""
    first_day = re.search(r'^-- -+ June$', test, re.M)
    if not first_day:
        sys.exit('made-up days: the first day of three_businesses.sql is not where it was')
    body = test[test.index('\nbegin;\n') + 1:first_day.start()]
    return re.sub(r'^select plan\(\d+\);$', 'select no_plan();', body, count=1, flags=re.M)


def function_of(test, name):
    """One pg_temp function of the test, with its text."""
    found = re.search(r'^create function pg_temp\.' + name + r'\(.*?\$f\$.*?\$f\$;$', test, re.M | re.S)
    if not found:
        sys.exit(f'made-up days: three_businesses.sql has no pg_temp.{name}')
    return found.group(0)


def main(seed, steps):
    test = TEST.read_text()
    print("\\set ON_ERROR_STOP on")
    print(start_of(test))
    for name in TAKEN:
        print(function_of(test, name))
    print((HERE / 'days.sql').read_text().replace(':SEED', str(seed)).replace(':STEPS', str(steps)))


if __name__ == '__main__':
    if len(sys.argv) != 3 or not all(a.isdigit() for a in sys.argv[1:]):
        sys.exit('usage: compose.py SEED STEPS')
    main(*map(int, sys.argv[1:]))
