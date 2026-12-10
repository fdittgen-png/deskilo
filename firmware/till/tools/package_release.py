#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""#4460 (E09) -- package one board's update: the image, its manifest, the manifest's signature and the checksums.

The manifest says what components/ota/update_manifest.c reads: the version, the source commit, the board profile and
chip, the image's length and SHA-256, where it is downloaded, the protocol and journal ranges, the lowest version the
policy permits, the signing key's id, the policy sequence and the end of the manifest. It is signed (ECDSA P-256,
SHA-256, DER) over its exact bytes with `openssl`, never with code of our own.

Packaging refuses an image larger than either update slot of the board's partition table (less the declared headroom),
a partition table without two update slots, a source that is not one commit, and in --production a development key,
a key id that is not a release key, or an image built to trust the development key (its build's sdkconfig.h, #4460:
CONFIG_DESKILO_OTA_DEV_TRUST). A package never holds a private key, a Wi-Fi setting or any secret: only the
image, `manifest.json`, `manifest.sig` and `SHA256SUMS`.

    package_release.py --image build/deskilo_till.bin --partitions partitions.csv --profile lcdwiki_e32r40t_v1 \\
        --chip esp32 --version 1.5.0 --min-version 1.2.0 --commit <40 hex> --url-base https://<releases>/till \\
        --key <ec-p256.pem> --key-id deskilo-dev-1 --policy-seq 8 --out dist/
"""
import argparse, csv, hashlib, io, json, os, re, subprocess, sys, tempfile, time

DEV_PREFIX = "deskilo-dev-"
RELEASE_PREFIX = "deskilo-rel-"
COMMIT = re.compile(r"^[0-9a-f]{40}$")
VERSION = re.compile(r"^\d{1,4}\.\d{1,4}\.\d{1,4}$")
KEY_ID = re.compile(r"^[a-z0-9-]{3,23}$")


class Refused(Exception):
    """Packaging stops: the reason is said, nothing is written."""


def update_slots(partitions_csv):
    """The sizes of the board's two update slots (ota_0, ota_1), read from its partition table."""
    sizes = {}
    rows = [r for r in csv.reader(io.StringIO(partitions_csv)) if r and not r[0].lstrip().startswith("#")]
    for r in rows:
        cells = [c.strip() for c in r]
        if len(cells) >= 5 and cells[1] == "app" and cells[2] in ("ota_0", "ota_1"):
            sizes[cells[2]] = int(cells[4], 0)
    if set(sizes) != {"ota_0", "ota_1"}:
        raise Refused("the partition table has no two update slots (ota_0 and ota_1)")
    return sizes["ota_0"], sizes["ota_1"]


def check_fits(image_len, partitions_csv, headroom):
    """The image fits both update slots with [headroom] bytes to spare; the room left is returned."""
    room = min(update_slots(partitions_csv)) - headroom
    if image_len > room:
        raise Refused(f"the image is {image_len} bytes: more than the {room} an update slot holds with its headroom")
    return room - image_len


def manifest_bytes(m):
    """The manifest's one spelling: its signature is over these bytes."""
    return json.dumps(m, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()


def build_manifest(a, image):
    if not COMMIT.match(a.commit):
        raise Refused("--commit must be one commit, 40 lower-case hex: a tag or a branch moves")
    for name in ("version", "min_version"):
        if not VERSION.match(getattr(a, name)):
            raise Refused(f"--{name.replace('_', '-')} must be major.minor.patch")
    if tuple(map(int, a.version.split("."))) < tuple(map(int, a.min_version.split("."))):
        raise Refused("the version is below the lowest the policy permits")
    if not KEY_ID.match(a.key_id):
        raise Refused("--key-id must be 3 to 23 of a-z, 0-9 and -")
    if a.production and not a.key_id.startswith(RELEASE_PREFIX):
        raise Refused(f"a production package is signed by a release key ({RELEASE_PREFIX}…), never a development key")
    if not a.url_base.startswith("https://"):
        raise Refused("--url-base must be https")
    name = f"{a.profile}-{a.version}.bin"
    return name, {
        "version": a.version,
        "min_version": a.min_version,
        "source_commit": a.commit,
        "profile": a.profile,
        "chip": a.chip,
        "image_size": len(image),
        "image_sha256": hashlib.sha256(image).hexdigest(),
        "url": f"{a.url_base.rstrip('/')}/{a.version}/{name}",
        "protocol_min": a.protocol_min,
        "protocol_max": a.protocol_max,
        "journal_schema": a.journal_schema,
        "journal_read_min": a.journal_read_min,
        "key_id": a.key_id,
        "policy_seq": a.policy_seq,
        "expires": a.expires,
    }


def openssl(*args, data=None):
    p = subprocess.run(["openssl", *args], input=data, capture_output=True)
    return p.returncode, p.stdout


def sign(data, key_pem_path):
    code, sig = openssl("dgst", "-sha256", "-sign", key_pem_path, data=data)
    if code != 0 or not sig:
        raise Refused("the manifest could not be signed with that key")
    return sig


def verify(data, sig, pub_pem_path):
    """True when [sig] is the signature of [data] by the key of [pub_pem_path] (openssl's own verification)."""
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(sig)
    try:
        code, _ = openssl("dgst", "-sha256", "-verify", pub_pem_path, "-signature", f.name, data=data)
        return code == 0
    finally:
        os.unlink(f.name)


def dev_trust_built(sdkconfig_h):
    """True when the build whose config/sdkconfig.h is [sdkconfig_h] trusts the development key."""
    with open(sdkconfig_h) as f:
        return re.search(r"^#define CONFIG_DESKILO_OTA_DEV_TRUST 1$", f.read(), re.M) is not None


def package(a):
    with open(a.image, "rb") as f:
        image = f.read()
    if a.production and not a.sdkconfig:
        raise Refused("a production package names its build's sdkconfig.h (--sdkconfig): what the image trusts is read there")
    if a.production and dev_trust_built(a.sdkconfig):
        raise Refused("this image trusts the development key: it is a development build, never a release")
    if a.production and a.dev_key_marker and os.path.exists(a.dev_key_marker):
        raise Refused("a development key is present in this signing environment: no production package here")
    with open(a.partitions) as f:
        spare = check_fits(len(image), f.read(), a.headroom)
    name, m = build_manifest(a, image)
    body = manifest_bytes(m)
    sig = sign(body, a.key)
    os.makedirs(a.out, exist_ok=True)
    files = {name: image, "manifest.json": body, "manifest.sig": sig}
    for n, b in files.items():
        with open(os.path.join(a.out, n), "wb") as f:
            f.write(b)
    with open(os.path.join(a.out, "SHA256SUMS"), "w") as f:
        for n, b in sorted(files.items()):
            f.write(f"{hashlib.sha256(b).hexdigest()}  {n}\n")
    return m, spare


def parser():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--image", required=True)
    ap.add_argument("--partitions", required=True)
    ap.add_argument("--headroom", type=int, default=64 * 1024, help="bytes each update slot keeps free")
    ap.add_argument("--profile", required=True)
    ap.add_argument("--chip", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--min-version", required=True)
    ap.add_argument("--commit", required=True)
    ap.add_argument("--url-base", required=True)
    ap.add_argument("--key", required=True, help="the signing key (EC P-256, PEM); never copied into the package")
    ap.add_argument("--key-id", required=True)
    ap.add_argument("--policy-seq", type=int, required=True)
    ap.add_argument("--expires", type=int, default=int(time.time()) + 365 * 86400)
    ap.add_argument("--protocol-min", type=int, default=1)
    ap.add_argument("--protocol-max", type=int, default=1)
    ap.add_argument("--journal-schema", type=int, default=0)
    ap.add_argument("--journal-read-min", type=int, default=0)
    ap.add_argument("--production", action="store_true", help="a release package: a release key only")
    ap.add_argument("--dev-key-marker", default=None, help="a file whose presence marks a development signing environment")
    ap.add_argument("--sdkconfig", default=None, help="the build's config/sdkconfig.h (required with --production)")
    ap.add_argument("--out", required=True)
    return ap


def main(argv=None):
    a = parser().parse_args(argv)
    try:
        m, spare = package(a)
    except Refused as e:
        print(f"not packaged: {e}", file=sys.stderr)
        return 1
    print(f"packaged {m['profile']} {m['version']} ({m['image_size']} bytes, {spare} spare in the slot) "
          f"signed by {m['key_id']}{'' if a.production else ' (development: not for release)'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
