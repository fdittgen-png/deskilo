#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4460 (E09) -- the release package, with keys made for this run only in a temporary directory:
  signature_package_test  openssl's own verification takes a test-signed manifest; a changed byte, another key or no
                          signature is refused
  ota_partition_test      an image fits both update slots with its headroom, one byte more is refused, and a partition
                          table without two update slots refuses packaging
  release_identity_test   the manifest names the built commit and profile; a moving ref is no source; a production
                          package refuses a development key; no private key is ever in the package"""
import json, os, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import package_release as pr  # noqa: E402

fails = 0


def check(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += 0 if cond else 1


tmp = tempfile.mkdtemp(prefix="till-release-test-")


def key(name):
    pem, pub = os.path.join(tmp, name + ".pem"), os.path.join(tmp, name + ".pub")
    subprocess.run(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", pem], check=True)
    subprocess.run(["openssl", "ec", "-in", pem, "-pubout", "-out", pub], check=True, capture_output=True)
    return pem, pub


dev, dev_pub = key("dev")
other, other_pub = key("other")
with open(os.path.join(here, "..", "partitions.csv")) as f:
    PARTS = f.read()
slot = min(pr.update_slots(PARTS))
HEADROOM = 64 * 1024


def image(n):
    p = os.path.join(tmp, f"image-{n}.bin")
    with open(p, "wb") as f:
        f.write(bytes((i * 7) & 0xFF for i in range(n)))
    return p


def args(img, out, **over):
    a = ["--image", img, "--partitions", os.path.join(here, "..", "partitions.csv"), "--profile", "lcdwiki_e32r40t_v1",
         "--chip", "esp32", "--version", "1.5.0", "--min-version", "1.2.0",
         "--commit", "1cf8592cede61f1b7bb8329a610ac2b847c57b60", "--url-base", "https://releases.example/till",
         "--key", dev, "--key-id", "deskilo-dev-1", "--policy-seq", "8", "--out", out]
    for k, v in over.items():
        flag = "--" + k.replace("_", "-")
        if flag in a:
            i = a.index(flag)
            if v is None:
                del a[i:i + 2]
            else:
                a[i + 1] = v
        elif v is True:
            a.append(flag)
        else:
            a += [flag, v]
    return a


def packaged(**over):
    out = tempfile.mkdtemp(dir=tmp)
    code = pr.main(args(over.pop("img", image(200_000)), out, **over))
    return code, out


# signature_package_test
code, out = packaged()
check(code == 0, "a development package is made")
body = open(os.path.join(out, "manifest.json"), "rb").read()
sig = open(os.path.join(out, "manifest.sig"), "rb").read()
check(pr.verify(body, sig, dev_pub), "openssl verifies its manifest with the development public key")
changed = bytearray(body)
changed[10] ^= 1
check(not pr.verify(bytes(changed), sig, dev_pub), "one changed byte of the manifest is refused")
check(not pr.verify(body, sig, other_pub), "another key's verification refuses it")
check(not pr.verify(body, b"", dev_pub), "a manifest without a signature is refused")
m = json.loads(body)
img = open(os.path.join(out, "lcdwiki_e32r40t_v1-1.5.0.bin"), "rb").read()
import hashlib  # noqa: E402
check(m["image_size"] == len(img) and m["image_sha256"] == hashlib.sha256(img).hexdigest(), "the manifest names the image's length and hash")
sums = open(os.path.join(out, "SHA256SUMS")).read()
check(all(n in sums for n in ("manifest.json", "manifest.sig", "lcdwiki_e32r40t_v1-1.5.0.bin")), "every file has its checksum")
check(body == pr.manifest_bytes(m), "the manifest is in its one spelling: what is signed is what is read")

# ota_partition_test
check(pr.main(args(image(slot - HEADROOM), tempfile.mkdtemp(dir=tmp))) == 0, "an image of exactly a slot less its headroom fits")
check(pr.main(args(image(slot - HEADROOM + 1), tempfile.mkdtemp(dir=tmp))) == 1, "one byte more is refused")
broken = os.path.join(tmp, "one-slot.csv")
with open(broken, "w") as f:
    f.write("\n".join(l for l in PARTS.splitlines() if not l.startswith("ota_1")))
check(pr.main(args(image(1000), tempfile.mkdtemp(dir=tmp), partitions=broken)) == 1, "a table with one update slot refuses packaging")
with open(os.path.join(here, "..", "partitions_p4.csv")) as f:
    p4 = min(pr.update_slots(f.read()))
check(p4 == 0x400000 and slot == 0x1A0000, "the slots are read from each board's own table (4 MB on the P4, 1664 KB here)")

# release_identity_test
release_cfg = os.path.join(tmp, "release-sdkconfig.h")
with open(release_cfg, "w") as f:
    f.write("#define CONFIG_IDF_TARGET \"esp32\"\n")
dev_cfg = os.path.join(tmp, "dev-sdkconfig.h")
with open(dev_cfg, "w") as f:
    f.write("#define CONFIG_IDF_TARGET \"esp32\"\n#define CONFIG_DESKILO_OTA_DEV_TRUST 1\n")
code, out = packaged(commit="master")
check(code == 1, "a branch name is no source: the commit is pinned")
code, out = packaged(production=True, sdkconfig=release_cfg)
check(code == 1, "a production package refuses a development key")
code, out = packaged(production=True, key_id="deskilo-rel-1", sdkconfig=release_cfg)
check(code == 0, "and is made with a release key id")
code, out = packaged(production=True, key_id="deskilo-rel-1")
check(code == 1, "a production package names the build's sdkconfig.h")
code, out = packaged(production=True, key_id="deskilo-rel-1", sdkconfig=dev_cfg)
check(code == 1, "an image built to trust the development key is never a release")
code, out = packaged(sdkconfig=dev_cfg)
check(code == 0, "it is packaged as a development update")
marker = os.path.join(tmp, "dev-signing-environment")
open(marker, "w").close()
code, out = packaged(production=True, key_id="deskilo-rel-1", dev_key_marker=marker, sdkconfig=release_cfg)
check(code == 1, "never where a development key is present")
code, out = packaged()
check(sorted(os.listdir(out)) == sorted(["SHA256SUMS", "lcdwiki_e32r40t_v1-1.5.0.bin", "manifest.json", "manifest.sig"]),
      "the package holds the image, the manifest, its signature and the checksums only")
leaked = any(b"PRIVATE KEY" in open(os.path.join(out, n), "rb").read() for n in os.listdir(out))
check(not leaked, "no private key is in it")
m = json.load(open(os.path.join(out, "manifest.json")))
check(m["source_commit"] == "1cf8592cede61f1b7bb8329a610ac2b847c57b60" and m["profile"] == "lcdwiki_e32r40t_v1",
      "the manifest names the built commit and profile")
code, _ = packaged(version="1.1.0")
check(code == 1, "a version below the policy's lowest is not packaged")
code, _ = packaged(url_base="http://releases.example")
check(code == 1, "a download that is not https is not packaged")

# the one spelling both sides read: the board's parser reads this fixture (manifest_validation_test.c)
import types  # noqa: E402
fixture = os.path.join(here, "..", "test", "host", "fixtures", "update_manifest.json")
fixed = types.SimpleNamespace(commit="1cf8592cede61f1b7bb8329a610ac2b847c57b60", version="1.5.0", min_version="1.2.0",
                              key_id="deskilo-rel-1", production=False, url_base="https://releases.example/till",
                              profile="lcdwiki_e32r40t_v1", chip="esp32", protocol_min=1, protocol_max=1, journal_schema=2,
                              journal_read_min=1, policy_seq=8, expires=1767000000)
_, fm = pr.build_manifest(fixed, b"x" * 1400000)
check(open(fixture, "rb").read() == pr.manifest_bytes(fm) + b"\n", "the board's fixture is what the packager writes")

import shutil  # noqa: E402
shutil.rmtree(tmp, ignore_errors=True)
sys.exit(1 if fails else 0)
