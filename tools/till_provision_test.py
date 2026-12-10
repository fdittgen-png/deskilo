#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4466 -- what tools/till_provision.py writes to a board, without a board: up to three networks in the order given, the
first required; every row the board's flash holds exactly (each key has its limit); only an https server."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import till_provision as tp  # noqa: E402

fails = 0


def check(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += 0 if cond else 1


def answers(*said):
    it = iter(said)
    return lambda _prompt: next(it)


def exits(f):
    try:
        f()
    except SystemExit:
        return True
    return False


one = tp.network_rows(answers("Front", ""), answers("front-key"))
check(one == [("ssid", "Front"), ("wifi_pass", "front-key")], "one network: the keys a board set up before #4466 reads")
three = tp.network_rows(answers("Front", "Back", "Hall"), answers("a", "b", "c"))
check([k for k, _ in three] == ["ssid", "wifi_pass", "ssid2", "wifi_pass2", "ssid3", "wifi_pass3"], "three, in the order given")
check(len(tp.network_rows(answers("A", "B", "C", "D"), answers("a", "b", "c"))) == 6, "a fourth is never asked")
check(exits(lambda: tp.network_rows(answers(""), answers())), "no network: nothing is written")
for key in (k for pair in tp.NET_KEYS for k in pair):
    check(key in tp.LIMITS, f"{key} has its limit in the board's flash")
rows = [("lang", "en"), ("role", "till"), *three, ("url", tp.DEFAULT_URL), ("anon", "sb_publishable_x")]
check(not exits(lambda: tp.check(rows)), "a whole setup passes the checks")
check(exits(lambda: tp.check([("ssid", "x" * 33)])), "a network name longer than the board holds is refused")
check(exits(lambda: tp.check([("wifi_pass2", "a\nb")])), "a line break in a password is refused")
check(exits(lambda: tp.check([("url", "http://example.com")])), "a server that is not https is refused")
check(tp.server_ok("https://abc.supabase.co") and not tp.server_ok("https://user@abc.supabase.co"), "the board's server rule")
sys.exit(1 if fails else 0)
