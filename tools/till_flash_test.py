#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4474 -- the flash guard decides by the board's MAC: an image of another profile than the one a board is registered with
is refused, an unknown board is flashed only once its profile is named, and the name must be the image's."""
import os, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from till_flash import decide, image_profile  # noqa: E402

E40, E28, IDEA = "lcdwiki_e32r40t_v1", "lcdwiki_e32r28t_v1", "ideaspark_st7789_v1"
A, B = "d4:e9:f4:08:44:24", "b4:a6:4a:a3:70:20"
known = {A: E40, B: E28}
fails = 0


def check(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += 0 if cond else 1


check(decide(A, E40, known)[0], "a registered board takes an image of its own profile")
check(not decide(A, E28, known)[0], "and refuses another profile's image (the E32R40T given the E32R28T image)")
check(not decide(B, E40, known)[0], "the E32R28T refuses the E32R40T image")
check(not decide(B, IDEA, known)[0], "and the ideaspark image")
check(decide(B.upper(), E28, known)[0], "a MAC is matched whatever its case")
check(not decide("ff:ee:dd:cc:bb:aa", E40, known)[0], "a board never flashed here is refused until its profile is named")
ok, _, rec = decide("ff:ee:dd:cc:bb:aa", E40, known, register=E40)
check(ok and rec == E40, "named with the image's profile, it is flashed and recorded")
check(not decide("ff:ee:dd:cc:bb:aa", E40, known, register=E28)[0], "named with another profile than the image's, it is refused")
check(not decide(A, E40, known, register=E28)[0], "a registered board is not renamed by --register")
check(not decide(None, E40, known)[0], "a MAC that could not be read refuses")
check(not decide(A, None, known)[0], "an image that names no profile refuses")
check(not decide("ff:ee:dd:cc:bb:aa", E40, known, register="cyd")[0], "a --register of no known profile refuses")

with tempfile.TemporaryDirectory() as d:
    os.makedirs(os.path.join(d, "config"))
    with open(os.path.join(d, "config", "sdkconfig.h"), "w") as f:
        f.write("#define CONFIG_FOO 1\n#define CONFIG_DESKILO_BOARD_E32R28T 1\n")
    check(image_profile(d) == E28, "the image's profile is read from its build's sdkconfig.h")
    with open(os.path.join(d, "config", "sdkconfig.h"), "w") as f:
        f.write("#define CONFIG_FOO 1\n")
    check(image_profile(d) is None, "a build that names no board has no profile")

print("till_flash: %d failed" % fails)
sys.exit(1 if fails else 0)
