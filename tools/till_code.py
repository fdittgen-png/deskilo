#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Send a board without touch its connection code over USB (#4472): the price tag.

    python3 tools/till_code.py --port /dev/cu.usbserial-310

The code is the one Deskilo > Devices gives for this board, after its QR code was scanned (hold BOOT for 3 seconds to
show it). It is valid once, for this board only. The board takes it as if it were typed on a touchscreen; its screen
then says whether it waits for your approval.
"""
import argparse
import re
import sys

CODE = re.compile(r"^[0-9A-Za-z -]{12,16}$")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", required=True)
    a = ap.parse_args()
    try:
        import serial  # pyserial
    except ImportError:
        sys.exit("pyserial is needed: pip install pyserial")
    code = input("Connection code from Deskilo > Devices: ").strip()
    if not CODE.match(code):
        sys.exit("a connection code is 12 letters and digits, such as K7M2-9QXR-4TNB")
    # no reset: the board keeps running and reads the line
    s = serial.Serial()
    s.port, s.baudrate, s.timeout = a.port, 115200, 1
    s.dtr = False   # set before opening: the lines held low, the board is not reset
    s.rts = False
    s.open()
    try:
        s.write(f"code {code}\n".encode())
        s.flush()
    finally:
        s.close()
    print("Sent. The board's screen says whether it waits for your approval in Deskilo > Devices.")


if __name__ == "__main__":
    main()
