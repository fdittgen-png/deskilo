#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4466 -- package one board's first install for the app's own flasher: every image the board's flash needs (bootloader,
partition table, update data, the till), where each goes, its length and SHA-256, the board profile and the chip.

The app downloads `install.json` with the web app, refuses a package whose profile or chip is not the board's, checks
each image's SHA-256 before it writes a byte, and has the board compute the MD5 of what it wrote. Where each image goes
is what the build says (its flasher_args.json), never a number of our own.

#5257 -- it also names the flash the images are built for (its size and the mode it is read in, as the build's flasher
writes them) and the ESP-IDF that built them: the app compares the flash with the board's before it writes.

    package_install.py --build build-ideaspark --version 1.5.0 --commit <40 hex> --out dist/ideaspark_st7789_v1

A package holds the images and `install.json` only: no key, no Wi-Fi setting, no secret.
"""
import argparse, hashlib, json, os, re, shutil, sys

PROFILES = {
    "CONFIG_DESKILO_BOARD_E32R40T": "lcdwiki_e32r40t_v1",
    "CONFIG_DESKILO_BOARD_IDEASPARK": "ideaspark_st7789_v1",
    "CONFIG_DESKILO_BOARD_E32R28T": "lcdwiki_e32r28t_v1",
    "CONFIG_DESKILO_BOARD_CROWPANEL_P4": "elecrow_p4_101_v1",
}
CHIPS = ("esp32", "esp32p4")
COMMIT = re.compile(r"^[0-9a-f]{40}$")
VERSION = re.compile(r"^\d{1,4}\.\d{1,4}\.\d{1,4}$")
FLASH_SIZE = re.compile(r"^\d{1,3}MB$")
FLASH_MODES = ("qio", "qout", "dio", "dout")
FORMAT = 1


class Refused(Exception):
    """Packaging stops: the reason is said, nothing is written."""


def build_profile(sdkconfig_h):
    found = [p for k, p in PROFILES.items() if re.search(r"^#define %s 1$" % k, sdkconfig_h, re.M)]
    if len(found) != 1:
        raise Refused("the build names no single board profile")
    return found[0]


def build_chip(sdkconfig_h):
    m = re.search(r'^#define CONFIG_IDF_TARGET "([a-z0-9]+)"$', sdkconfig_h, re.M)
    chip = m.group(1) if m else "esp32"
    if chip not in CHIPS:
        raise Refused("the build is for a chip the app does not flash: %s" % chip)
    return chip


def build_flash(flasher_args, sdkconfig_h):
    """The flash the build is for: its size (4MB) and mode (dio), refused where the flasher and the configuration differ."""
    settings = flasher_args.get("flash_settings") or {}
    out = {}
    for field, key in (("flash_size", "CONFIG_ESPTOOLPY_FLASHSIZE"), ("flash_mode", "CONFIG_ESPTOOLPY_FLASHMODE")):
        m = re.search(r'^#define %s "([A-Za-z0-9]+)"$' % key, sdkconfig_h, re.M)
        said, meant = settings.get(field), m.group(1) if m else None
        # the configuration names a mode the flasher writes as another for the first start (qio as dio): the flasher's counts
        if not said or meant is None or (field == "flash_size" and said != meant):
            raise Refused("the build's %s is not one: its flasher says %s, its configuration %s" % (field, said, meant))
        out[field] = said
    if not FLASH_SIZE.match(out["flash_size"]) or out["flash_mode"] not in FLASH_MODES:
        raise Refused("the build is for a flash the app does not know: %s, %s" % (out["flash_size"], out["flash_mode"]))
    return out


def build_idf(sdkconfig_h):
    m = re.search(r'^#define CONFIG_IDF_INIT_VERSION "(\d+\.\d+\.\d+)[^"]*"$', sdkconfig_h, re.M)
    if not m:
        raise Refused("the build does not say which ESP-IDF made it")
    return m.group(1)


def images(flasher_args):
    """The images in flash order: (offset, path in the build), refusing overlaps and offsets that are not 4 KiB aligned."""
    files = flasher_args.get("flash_files") or {}
    if not files:
        raise Refused("the build names no image to flash")
    out = sorted((int(off, 0), path) for off, path in files.items())
    for off, _ in out:
        if off % 0x1000:
            raise Refused("an image does not start on a 4 KiB sector: 0x%x" % off)
    return out


def package(build, version, commit, out):
    if not VERSION.match(version):
        raise Refused("the version is not three numbers: %s" % version)
    if not COMMIT.match(commit):
        raise Refused("the source is not one commit: %s" % commit)
    with open(os.path.join(build, "config", "sdkconfig.h")) as f:
        sdk = f.read()
    with open(os.path.join(build, "flasher_args.json")) as f:
        args = json.load(f)
    profile, chip = build_profile(sdk), build_chip(sdk)
    named = (args.get("extra_esptool_args") or {}).get("chip", chip)
    if named != chip:
        raise Refused("the build's flasher names %s, its configuration %s" % (named, chip))
    flash, idf = build_flash(args, sdk), build_idf(sdk)
    entries, end = [], 0
    for off, rel in images(args):
        with open(os.path.join(build, rel), "rb") as f:
            data = f.read()
        if off < end:
            raise Refused("the image at 0x%x overlaps the one before it" % off)
        end = off + len(data)
        name = os.path.basename(rel)
        entries.append({"offset": off, "file": name, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
    if len({e["file"] for e in entries}) != len(entries):
        raise Refused("two images share a file name")
    manifest = {"format": FORMAT, "profile": profile, "chip": chip, "version": version, "commit": commit,
                "flash_size": flash["flash_size"], "flash_mode": flash["flash_mode"], "idf_version": idf,
                "images": entries}
    os.makedirs(out, exist_ok=True)
    for (_, rel), e in zip(images(args), entries):
        shutil.copyfile(os.path.join(build, rel), os.path.join(out, e["file"]))
    with open(os.path.join(out, "install.json"), "w") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")
    return manifest


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--commit", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    try:
        m = package(a.build, a.version, a.commit, a.out)
    except Refused as e:
        print("refused: %s" % e, file=sys.stderr)
        return 3
    print("install package %s %s: %d images" % (m["profile"], m["version"], len(m["images"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
