#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Flash a DesKilo till board, refusing an image built for another board (#4474).

Two boards of different models read the same chip (an E32R40T and an E32R28T both report ESP32-D0WD-V3), so neither the
chip, nor the port, nor an earlier log says which board is plugged. A board is known by its MAC: this tool keeps, outside
the repository, which profile each MAC was flashed with, and refuses to write an image of another profile to it.

    . ~/esp/esp-idf/export.sh
    python3 tools/till_flash.py --port /dev/cu.usbserial-2110 --build firmware/till/build-e32r28t
    # a board this machine has never flashed: name its model once, after looking at it
    python3 tools/till_flash.py --port /dev/cu.usbserial-2110 --build firmware/till/build-e32r28t --register lcdwiki_e32r28t_v1

The register is a JSON file of {mac: profile}: $DESKILO_TILL_BOARDS, else ~/.config/deskilo/till_boards.json.
"""
import argparse, json, os, re, subprocess, sys

PROFILES = {
    "CONFIG_DESKILO_BOARD_E32R40T": "lcdwiki_e32r40t_v1",
    "CONFIG_DESKILO_BOARD_IDEASPARK": "ideaspark_st7789_v1",
    "CONFIG_DESKILO_BOARD_E32R28T": "lcdwiki_e32r28t_v1",
    "CONFIG_DESKILO_BOARD_CROWPANEL_P4": "elecrow_p4_101_v1",   # #4675
}
MAC = re.compile(r"^([0-9a-f]{2}:){5}[0-9a-f]{2}$")


def image_profile(build_dir):
    """The profile an image was built for, read from its build's sdkconfig.h; None when it names none."""
    path = os.path.join(build_dir, "config", "sdkconfig.h")
    with open(path) as f:
        text = f.read()
    found = [p for k, p in PROFILES.items() if re.search(r"^#define %s 1$" % k, text, re.M)]
    return found[0] if len(found) == 1 else None


def decide(mac, profile, known, register=None):
    """Whether an image of [profile] may be written to the board [mac], given the register [known] ({mac: profile}) and the
    profile the person names with --register. Returns (allowed, reason, profile to record or None)."""
    mac = (mac or "").lower()
    if not MAC.match(mac):
        return False, "the board's MAC could not be read", None
    if profile not in PROFILES.values():
        return False, "the image names no known board profile", None
    if register is not None and register not in PROFILES.values():
        return False, "--register names no known board profile: %s" % register, None
    held = known.get(mac)
    if held is not None:
        if held != profile:
            return False, "board %s is a %s; this image is for %s" % (mac, held, profile), None
        if register is not None and register != held:
            return False, "board %s is registered as %s, not %s" % (mac, held, register), None
        return True, "board %s is a %s" % (mac, held), None
    if register is None:
        return False, ("board %s has never been flashed here: look at it and run again with --register <its profile>"
                       % mac), None
    if register != profile:
        return False, "board %s is named %s; this image is for %s" % (mac, register, profile), None
    return True, "board %s registered as %s" % (mac, register), register


def image_chip(build_dir):
    """#4675 -- the chip an image was built for (esptool's name: esp32, esp32p4), read from its build's sdkconfig.h; esp32
    for a build that names none, as every board before the ESP32-P4 was one."""
    with open(os.path.join(build_dir, "config", "sdkconfig.h")) as f:
        m = re.search(r'^#define CONFIG_IDF_TARGET "([a-z0-9]+)"$', f.read(), re.M)
    return m.group(1) if m else "esp32"


def register_path():
    return os.environ.get("DESKILO_TILL_BOARDS") or os.path.expanduser("~/.config/deskilo/till_boards.json")


def read_mac(port, chip):
    # #4761 -- the board stays in its download mode after the check: a reset here drops an ESP32-P4's own USB port (it
    # is the chip's, not a separate USB-serial chip's) before the write that follows can open it
    out = subprocess.run(["esptool.py", "--port", port, "--chip", chip, "--after", "no_reset", "read_mac"],
                         capture_output=True, text=True)
    m = re.search(r"MAC: ((?:[0-9a-f]{2}:){5}[0-9a-f]{2})", out.stdout + out.stderr)
    return m.group(1) if m else None


def port_settled(port, timeout=20.0, quiet=2.0):
    """#4761 -- waits until [port] has been there for [quiet] seconds: an ESP32-P4's own USB port goes away for a moment
    after the MAC check closes it and comes back, and a write opened in that gap fails with 'the port is busy'."""
    import time
    seen = None
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if os.path.exists(port):
            seen = seen or time.monotonic()
            if time.monotonic() - seen >= quiet:
                return True
        else:
            seen = None
        time.sleep(0.25)
    return False


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", required=True)
    ap.add_argument("--build", required=True, help="the image's build directory, e.g. firmware/till/build-e32r28t")
    ap.add_argument("--register", help="the profile of a board this machine has never flashed")
    a = ap.parse_args()
    profile = image_profile(a.build)
    chip = image_chip(a.build)
    path = register_path()
    known = json.load(open(path)) if os.path.exists(path) else {}
    mac = read_mac(a.port, chip)
    ok, reason, record = decide(mac, profile, known, a.register)
    print(("flash: " if ok else "refused: ") + reason)
    if not ok:
        return 3
    if record:
        known[mac.lower()] = record
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            json.dump(known, f, indent=2, sort_keys=True)
    port_settled(a.port)
    return subprocess.run(["esptool.py", "--chip", chip, "--port", a.port, "-b", "460800", "--before", "default_reset",
                           "--after", "hard_reset", "write_flash", "@flash_args"], cwd=a.build).returncode


if __name__ == "__main__":
    sys.exit(main())
