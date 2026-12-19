// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- a board without Wi-Fi reaches its installation over its USB cable, through the app on the computer it is
// plugged into (the board's native USB port: USB-Serial-JTAG; the log console stays on its UART). The app carries
// ciphertext only: the board opens each stream to its own configured host on 443 (usb_link_mux.h), runs TLS on it and
// checks the server itself (usb_tls.h), and speaks HTTP/1.1 over it (usb_http.h). Built with CONFIG_DESKILO_NET_USB_LINK.
#pragma once
#include <stdbool.h>
#include <stddef.h>

// Starts the link: the cable's driver, the reader that feeds the link, and the board's hello (its id and firmware, shown
// by the app, never trusted). The target is the host of the board's configured server; false when the address or the
// cable cannot be used. #5124: the app's challenge is answered with [device_id], that host and [secret_hash] (the hash
// the board's QR shows, usb_link_proof.h).
bool usb_link_start(const char *server_url, const char *device_id, const char *secret_hash, const char *firmware);

// One request to the installation over the link: [method] [path] (after the server's own path) with [body] (NULL: none),
// the answer's body into [out] (at most [cap] - 1 bytes, NUL-terminated). The answer's status, or -1 when there is none
// (no computer relaying, a refused server, a cut cable, a time-out): a request is never sent twice.
int usb_link_http(const char *method, const char *path, const char *anon, const char *body, char *out, size_t cap);

// Where the board stands with its installation, said in its hello from now on ("enroll", "pending", "asking",
// "selling": ulh_link_name). May be called before the link starts.
void usb_link_state(const char *link);

// The first screen of the board's use ([role]) is drawn, with the settings of revision [rev]: its hello says it is
// ready from now on (usb_link_hello.h). May be called before the link starts.
void usb_link_ready(const char *role, int rev);
