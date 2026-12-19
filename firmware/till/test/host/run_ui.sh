#!/usr/bin/env bash
# #4456 host LVGL action tests of the board's screens (main/ui.c) in five languages. Needs the LVGL the board build
# downloads (managed_components/, after one `idf.py build`) and the ESP-IDF's cJSON (IDF_PATH, else ~/esp/esp-idf).
# Exit 0 = all passed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
till="$here/../.."
idf=${IDF_PATH:-$HOME/esp/esp-idf}
lvgl="$till/managed_components/lvgl__lvgl"
[[ -d "$lvgl/src" ]] || { echo "LVGL not found: run idf.py build once in firmware/till"; exit 2; }
[[ -f "$idf/components/json/cJSON/cJSON.c" ]] || { echo "cJSON not found under $idf: set IDF_PATH to the ESP-IDF"; exit 2; }
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
objs=()
for f in $(find "$lvgl/src" -name '*.c'); do
  o="$out/$(echo "$f" | sed 's#[/.]#_#g').o"
  cc -c -std=gnu11 -w -DLV_CONF_INCLUDE_SIMPLE -I"$here/lvgl" -I"$lvgl" "$f" -o "$o" &
  objs+=("$o")
  (( ${#objs[@]} % 8 == 0 )) && wait
done
wait
cc -std=gnu11 -Wall -Wno-unused-parameter -DLV_CONF_INCLUDE_SIMPLE -I"$here/lvgl" -I"$lvgl" -I"$till/main" -I"$here/stubs" -I"$idf/components/json/cJSON" \
  "$here/ui_action_test.c" "$here/trace_host.c" "$till/main/ui.c" "$till/main/enroll.c" "$till/main/touch_cal.c" "$till/main/strings.c" "$till/main/money_text.c" "$till/main/board_layout.c" "$till/main/text_copy.c" "$till/main/kiosk.c" "$till/main/session_ui.c" "$till/main/session.c" "$idf/components/json/cJSON/cJSON.c" \
  "$till/main/till_font_14.c" "$till/main/till_font_16.c" "$till/main/till_font_20.c" "$till/main/till_font_28.c" \
  "${objs[@]}" -o "$out/ui_action_test"
"$out/ui_action_test"
# #4457 terminal_session_ui -- the till drawer's panel at 480 x 320 in five languages
cc -std=gnu11 -Wall -Wno-unused-parameter -DLV_CONF_INCLUDE_SIMPLE -I"$here/lvgl" -I"$lvgl" -I"$till/main" -I"$here/stubs" -I"$idf/components/json/cJSON" \
  "$here/session_ui_test.c" "$here/trace_host.c" "$till/main/ui.c" "$till/main/enroll.c" "$till/main/touch_cal.c" "$till/main/strings.c" "$till/main/money_text.c" "$till/main/board_layout.c" "$till/main/text_copy.c" "$till/main/kiosk.c" "$till/main/session_ui.c" "$till/main/session.c" "$idf/components/json/cJSON/cJSON.c" \
  "$till/main/till_font_14.c" "$till/main/till_font_16.c" "$till/main/till_font_20.c" "$till/main/till_font_28.c" \
  "${objs[@]}" -o "$out/session_ui_test"
"$out/session_ui_test"
