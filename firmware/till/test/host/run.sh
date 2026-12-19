#!/usr/bin/env bash
# #4456 host tests of the payment rules; needs ESP-IDF for cJSON (IDF_PATH, else ~/esp/esp-idf). Exit 0 = all passed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
idf=${IDF_PATH:-$HOME/esp/esp-idf}
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/pay_logic_test.c" "$here/../../main/pay_logic.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/pay_logic_test"
"$out/pay_logic_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" \
  "$here/board_logic_test.c" "$here/../../main/boot_button.c" "$here/../../main/pairing_code.c" "$here/../../main/readable_code.c" -o "$out/board_logic_test"
"$out/board_logic_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/readable_code_test.c" "$here/../../main/readable_code.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/readable_code_test"
"$out/readable_code_test" "$here/../../../../test/fixtures/device_pairing_codes.json"
# #4906 -- the USB link's frames, against the vectors the app passes too
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/usb_link_frame_test.c" "$here/../../main/usb_link_frame.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/usb_link_frame_test"
"$out/usb_link_frame_test" "$here/../../../../test/fixtures/usb_link_frames.json"
# the board's hello: its link and, once its first screen is drawn, ready with its use and its settings' revision
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/usb_link_hello_test.c" "$here/../../main/usb_link_hello.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/usb_link_hello_test"
"$out/usb_link_hello_test" "$here/../../../../test/fixtures/usb_link_hello.json"
# #4906 -- the board's side of its USB link: its own target only, nothing before accepted, fixed memory
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/usb_link_mux_test.c" "$here/../../main/usb_link_mux.c" "$here/../../main/usb_link_frame.c" -o "$out/usb_link_mux_test"
"$out/usb_link_mux_test"
# #4906 -- the USB link's HTTP/1.1: answers in any pieces, chunked or sized, never read past the buffer
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/usb_http_test.c" "$here/../../main/usb_http.c" -o "$out/usb_http_test"
"$out/usb_http_test"
# #4452 -- the contract's amounts through the board's own reader, the fixture the app and the edge adapter read
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/contract_test.c" "$here/../../main/pay_logic.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/contract_test"
"$out/contract_test" "$here/../../../../contracts/embedded_till/v1/fixtures/money_vectors.json"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/touch_cal_test.c" "$here/../../main/touch_cal.c" -o "$out/touch_cal_test"
"$out/touch_cal_test"
# #4453 -- the panel and the touch on their one SPI bus: never together, every wait and transfer bounded
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/shared_spi_test.c" "$here/../../main/shared_spi.c" -o "$out/shared_spi_test"
"$out/shared_spi_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/server_url_test.c" "$here/../../main/server_url.c" -o "$out/server_url_test"
"$out/server_url_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/text_copy_test.c" "$here/../../main/text_copy.c" -o "$out/text_copy_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/basket_test.c" "$here/../../main/basket.c" -o "$out/basket_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/enroll_test.c" "$here/../../main/enroll.c" -o "$out/enroll_test"
"$out/enroll_test"
# #4455 -- when the board reports the payment it keeps, and its words for a code refused while it keeps one
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/pending_report_test.c" "$here/../../main/pending_report.c" "$here/../../main/enroll.c" -o "$out/pending_report_test"
"$out/pending_report_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/layout_keys_test.c" "$here/../../main/layout_keys.c" "$here/../../main/board_layout.c" "$here/../../main/text_copy.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/layout_keys_test"
"$out/layout_keys_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/board_layout_test.c" "$here/../../main/board_layout.c" "$here/../../main/text_copy.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/board_layout_test"
"$out/board_layout_test" "$here/../../../../contracts/embedded_till/v1/fixtures/layout_cases.json"
"$out/basket_test"
"$out/text_copy_test"
# #4452 -- a catalogue's profile: the contract's protocol cases and the adapter's profiles, and when a new one is taken
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/profile_test.c" "$here/../../main/profile.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/profile_test"
"$out/profile_test" "$here/../../../../contracts/embedded_till/v1/fixtures"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/scope_test.c" "$here/../../main/pay_logic.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/scope_test"
"$out/scope_test" "$here/../../../../contracts/embedded_till/v1/fixtures"
# #4761 -- the kiosk's answer: its level and places, never Free unread, the places past what the board keeps
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" -I"$idf/components/json/cJSON" \
  "$here/kiosk_test.c" "$here/../../main/kiosk.c" "$here/../../main/text_copy.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/kiosk_test"
"$out/kiosk_test"
# #4519 -- the board's secret made once and kept across a restart; the lease token in memory only, never written or
# traced; a lease that ends sends the same basket again once taken, and never empties it
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" \
  "$here/device_test.c" "$here/../../main/device.c" "$here/stubs/nvs_host.c" "$here/stubs/esp_random_host.c" "$here/stubs/sha256_host.c" -o "$out/device_test"
"$out/device_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" \
  "$here/lease_test.c" "$here/../../main/lease.c" "$here/stubs/nvs_host.c" "$here/stubs/sha256_host.c" "$here/trace_host.c" -o "$out/lease_test"
"$out/lease_test" "$here/../../main"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" \
  "$here/sale_send_test.c" "$here/../../main/sale_send.c" "$here/../../main/basket.c" -o "$out/sale_send_test"
"$out/sale_send_test"
# #4457 -- the till's session: its states, the change kept before it is sent and asked again the same after a lost answer
# (terminal_cash_recovery, the largest command and one byte over), and the guard that keeps the board's setup
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$idf/components/json/cJSON" \
  "$here/session_test.c" "$here/../../main/session.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/session_test"
"$out/session_test"
# #4466 -- the networks a board tries in order and keeps, a board set up with one included
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" \
  "$here/wifi_order_test.c" "$here/../../main/wifi_order.c" "$here/../../main/cfg.c" "$here/../../main/server_url.c" "$here/stubs/nvs_host.c" -o "$out/wifi_order_test"
"$out/wifi_order_test"
# #4466 -- what the app hands a board over its setup link, kept only whole and valid; the link's proof
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$here/stubs" -I"$idf/components/json/cJSON" \
  "$here/prov_setup_test.c" "$here/../../main/prov_setup.c" "$here/../../main/prov_pop.c" "$here/../../main/cfg.c" \
  "$here/../../main/server_url.c" "$here/../../main/wifi_order.c" "$here/../../main/enroll.c" "$here/stubs/nvs_host.c" \
  "$idf/components/json/cJSON/cJSON.c" -o "$out/prov_setup_test"
"$out/prov_setup_test"
# #4460 (E09) -- an update's rules: the manifest judged against the board, the restart held while money or the drawer is in
# flight, and the new image proven or rolled back within bounded attempts
ota="$here/../../components/ota"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$ota" -I"$idf/components/json/cJSON" \
  "$here/manifest_validation_test.c" "$ota/update_manifest.c" "$idf/components/json/cJSON/cJSON.c" -o "$out/manifest_validation_test"
"$out/manifest_validation_test" "$here/fixtures/update_manifest.json"
# #4460 -- the manifest's signature and the image's write, with the board's own mbedTLS built for the host; the keys and
# the signature are made for the run only
mbed="$idf/components/mbedtls/mbedtls"
mkdir -p "$out/mbed"
(cd "$out/mbed" && cc -std=c99 -O1 -w -I"$mbed/include" -I"$mbed/library" -c "$mbed"/library/*.c && ar rcs libmbedcrypto.a ./*.o)
openssl ecparam -name prime256v1 -genkey -noout -out "$out/dev.pem" 2>/dev/null
openssl ec -in "$out/dev.pem" -pubout -out "$out/dev.pub" 2>/dev/null
openssl ecparam -name prime256v1 -genkey -noout -out "$out/other.pem" 2>/dev/null
openssl ec -in "$out/other.pem" -pubout -out "$out/other.pub" 2>/dev/null
openssl dgst -sha256 -sign "$out/dev.pem" -out "$out/manifest.sig" "$here/fixtures/update_manifest.json"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$ota" -I"$mbed/include" \
  "$here/update_trust_test.c" "$ota/update_trust.c" "$out/mbed/libmbedcrypto.a" -o "$out/update_trust_test"
"$out/update_trust_test" "$here/fixtures/update_manifest.json" "$out/manifest.sig" "$out/dev.pub" "$out/other.pub"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$ota" -I"$mbed/include" \
  "$here/ota_fault_injection_test.c" "$ota/update_download.c" "$ota/update_controller.c" "$out/mbed/libmbedcrypto.a" \
  -o "$out/ota_fault_injection_test"
"$out/ota_fault_injection_test"
# #5124 -- the board's answer to the app's challenge over its USB link, against the vectors the app checks too
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$mbed/include" -I"$idf/components/json/cJSON" \
  "$here/usb_link_proof_test.c" "$here/../../main/usb_link_proof.c" "$here/../../main/usb_link_mux.c" \
  "$here/../../main/usb_link_frame.c" "$idf/components/json/cJSON/cJSON.c" "$out/mbed/libmbedcrypto.a" -o "$out/usb_link_proof_test"
"$out/usb_link_proof_test" "$here/../../../../test/fixtures/usb_link_proof.json"
# #4906 -- TLS from the board over its USB link, against a real server: its own name on its CA's certificate only, no
# request byte before the handshake (the certificates are made for the run only)
bash "$here/usb_tls_certs.sh" "$out/usb_tls"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$here/../../main" -I"$mbed/include" \
  "$here/usb_tls_test.c" "$here/../../main/usb_tls.c" "$here/../../main/usb_link_mux.c" "$here/../../main/usb_link_frame.c" \
  "$out/mbed/libmbedcrypto.a" -o "$out/usb_tls_test"
# a server that speaks only TLS 1.1, from an OpenSSL (LibreSSL cannot): the board must refuse it
ossl=""
for o in openssl /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
  if "$o" version 2>/dev/null | grep -q '^OpenSSL'; then ossl=$o; break; fi
done
[ -n "$ossl" ] || { echo "usb_tls: no OpenSSL to serve TLS 1.1"; exit 1; }
port=$((20000 + RANDOM % 20000))
"$ossl" s_server -accept "$port" -tls1_1 -cipher 'DEFAULT:@SECLEVEL=0' -cert "$out/usb_tls/good.crt" \
  -key "$out/usb_tls/good.key" -quiet > "$out/usb_tls/old.out" 2>&1 &
old=$!
tls=0
"$out/usb_tls_test" "$out/usb_tls" "$port" || tls=$?
kill "$old" 2>/dev/null || true
wait "$old" 2>/dev/null || true
[ "$tls" = 0 ] || exit "$tls"
# #4460 -- the release package: signature, slot sizes, release identity (keys made for the run only)
python3 "$here/../../tools/package_release_test.py"
python3 "$here/../../tools/package_install_test.py"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$ota" \
  "$here/ota_activation_guard_test.c" "$ota/update_controller.c" -o "$out/ota_activation_guard_test"
"$out/ota_activation_guard_test"
cc -std=c11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$ota" \
  "$here/ota_health_state_test.c" "$ota/boot_health.c" "$ota/update_controller.c" -o "$out/ota_health_state_test"
"$out/ota_health_state_test"
# #4474 -- the flash guard: an image of another board profile than the one a board is registered with is refused
python3 "$here/../../../../tools/till_flash_test.py"
# #4466 -- what the provisioning tool writes: up to three networks, each key within what the flash holds
python3 "$here/../../../../tools/till_provision_test.py"
