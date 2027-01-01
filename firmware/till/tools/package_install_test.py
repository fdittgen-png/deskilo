#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4466 -- the first-install package the app flashes, from a fake build in a temporary directory:
  install_package_test  every image the build names is copied with its offset, size and SHA-256, and the board profile
                        and chip come from the build's configuration
  install_refusal_test  a build naming no profile, an overlap, an unaligned offset, a chip the flasher and the
                        configuration disagree on, a moving ref and a bad version are refused, and nothing is written
  install_flash_test    #5257: the flash the build is for (size and mode) and its ESP-IDF are named, and a build whose
                        flasher and configuration disagree on the size, or that names none of them, is refused"""
import hashlib, json, os, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import package_install as pi  # noqa: E402

fails = 0
COMMIT = "a" * 40


def check(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += 0 if cond else 1


def fake_build(profile_key="CONFIG_DESKILO_BOARD_IDEASPARK", chip="esp32", files=None, flasher_chip=None,
               flash=(("flash_mode", "dio"), ("flash_size", "4MB"), ("flash_freq", "40m")), size="4MB", idf="5.5.6"):
    d = tempfile.mkdtemp(prefix="till-install-test-")
    os.makedirs(os.path.join(d, "config"))
    os.makedirs(os.path.join(d, "bootloader"))
    os.makedirs(os.path.join(d, "partition_table"))
    with open(os.path.join(d, "config", "sdkconfig.h"), "w") as f:
        f.write('#define CONFIG_IDF_TARGET "%s"\n' % chip + ("#define %s 1\n" % profile_key if profile_key else "")
                + '#define CONFIG_ESPTOOLPY_FLASHMODE "dio"\n#define CONFIG_ESPTOOLPY_FLASHSIZE "%s"\n' % size
                + ('#define CONFIG_IDF_INIT_VERSION "%s"\n' % idf if idf else ""))
    files = files or {"0x1000": "bootloader/bootloader.bin", "0x8000": "partition_table/partition-table.bin",
                      "0xd000": "ota_data_initial.bin", "0x20000": "deskilo_till.bin"}
    for i, rel in enumerate(files.values()):
        with open(os.path.join(d, rel), "wb") as f:
            f.write(bytes((i * 7 + j) & 0xff for j in range(1000 + i * 100)))
    with open(os.path.join(d, "flasher_args.json"), "w") as f:
        json.dump({"flash_files": files, "extra_esptool_args": {"chip": flasher_chip or chip},
                   "flash_settings": dict(flash)}, f)
    return d


def refused(build, version="1.5.0", commit=COMMIT):
    out = tempfile.mkdtemp(prefix="till-install-out-")
    try:
        pi.package(build, version, commit, out)
    except pi.Refused:
        return not os.listdir(out)
    return False


# install_package_test
b = fake_build()
out = tempfile.mkdtemp(prefix="till-install-out-")
m = pi.package(b, "1.5.0", COMMIT, out)
check(m["profile"] == "ideaspark_st7789_v1" and m["chip"] == "esp32", "install_package_test: profile and chip from the build")
check([e["offset"] for e in m["images"]] == [0x1000, 0x8000, 0xd000, 0x20000], "install_package_test: images in flash order")
ok = True
for e in m["images"]:
    with open(os.path.join(out, e["file"]), "rb") as f:
        data = f.read()
    ok &= len(data) == e["size"] and hashlib.sha256(data).hexdigest() == e["sha256"]
check(ok, "install_package_test: each image copied with its size and SHA-256")
with open(os.path.join(out, "install.json")) as f:
    check(json.load(f) == m, "install_package_test: install.json is the manifest")
check(sorted(os.listdir(out)) == sorted(["install.json"] + [e["file"] for e in m["images"]]),
      "install_package_test: nothing but the images and install.json")
P4_FLASH = (("flash_mode", "dio"), ("flash_size", "16MB"), ("flash_freq", "80m"))
p4 = pi.package(fake_build("CONFIG_DESKILO_BOARD_CROWPANEL_P4", "esp32p4", flash=P4_FLASH, size="16MB"), "1.5.0", COMMIT, tempfile.mkdtemp())
check(p4["chip"] == "esp32p4" and p4["profile"] == "elecrow_p4_101_v1", "install_package_test: the P4 build is a P4 package")

# install_flash_test
check((m["flash_size"], m["flash_mode"], m["idf_version"]) == ("4MB", "dio", "5.5.6"),
      "install_flash_test: the flash and the ESP-IDF of the build")
check(p4["flash_size"] == "16MB", "install_flash_test: the P4's 16 MB")
check(refused(fake_build(flash=P4_FLASH)), "install_flash_test: flasher and configuration disagree on the size")
check(refused(fake_build(flash=())), "install_flash_test: a flasher that names no flash")
check(refused(fake_build(flash=(("flash_mode", "opi"), ("flash_size", "4MB")))), "install_flash_test: a mode the app does not know")
check(refused(fake_build(idf=None)), "install_flash_test: a build that does not say its ESP-IDF")

# install_refusal_test
check(refused(fake_build(profile_key=None)), "install_refusal_test: a build naming no profile")
check(refused(fake_build(files={"0x1000": "bootloader/bootloader.bin", "0x1200": "deskilo_till.bin"})),
      "install_refusal_test: an offset off a 4 KiB sector")
over = fake_build(files={"0x1000": "bootloader/bootloader.bin", "0x2000": "deskilo_till.bin"})
with open(os.path.join(over, "bootloader", "bootloader.bin"), "wb") as f:
    f.write(b"\x00" * 0x1001)   # one byte into the next image
check(refused(over), "install_refusal_test: an image that runs into the next")
check(refused(fake_build(chip="esp32", flasher_chip="esp32s3")), "install_refusal_test: flasher and configuration disagree")
check(refused(fake_build(chip="esp32s3")), "install_refusal_test: a chip the app does not flash")
check(refused(b, commit="master"), "install_refusal_test: a moving ref is no source")
check(refused(b, version="1.5"), "install_refusal_test: a version that is not three numbers")

sys.exit(1 if fails else 0)
