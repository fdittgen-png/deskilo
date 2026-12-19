// SPDX-License-Identifier: AGPL-3.0-or-later
// #4454/#4455 -- what the terminal keeps in its flash: the Wi-Fi, the Deskilo server and its public key, the role of this
// board and its language. Written by tools/till_provision.py. #4519: no person's sign-in: the board connects itself by
// the owner's code and sells under a cashier's lease (net.h); the business and the till it serves are the server's
// answer, held here in memory, never provisioned.
#pragma once
#include <stdbool.h>
#include "esp_err.h"
#include "wifi_order.h"

typedef struct {
    char role[8];        // "till" (picks products), "roll" (shows the receipt roll) "tag" (#4472: one item's price), "seat" (#4473),
                         // "kiosk" (#4761: a level's places) or "auto" (#4734: its use chosen in the app)
    wifi_net_t nets[WIFI_NETS];   // #4466: the networks in the order the board tries them (wifi_order.h); unset ones last
    int n_nets;
    char url[96];        // https://<ref>.supabase.co
    char anon[200];      // the project's public (publishable) key
    char workspace[40];  // the company: a uuid, from the server's answer (never provisioned)
    char workspace_name[48];
    char till[40];       // the till: a uuid, from the server's answer
    char lang[6];        // the screen's language: en, de, fr, es or it (English when unset)
    int rev;             // the revision the app wrote with these settings (0 when none): said once the board is ready
} cfg_t;

extern cfg_t g_cfg;

esp_err_t cfg_load(void);                  // reads the namespace; false fields stay empty
bool cfg_complete(void);                   // everything a board needs to sell or show the roll
esp_err_t cfg_erase(void);                 // the whole setup: networks, server, role, language
// #4600 -- whether the screen is turned tall: the published layout's orientation, kept so the board starts turned
bool cfg_tall(void);
esp_err_t cfg_set_tall(bool tall);
// #4761 -- a board with a keypad whose use is chosen in the app ("auto"): the use the app last named ("till", "kiosk",
// "tag", "seat"), kept so the board starts on that screen; "" before one was named. Only a cache: the server's answer
// decides, and a board whose use changed starts again on the new one.
void cfg_chosen_use(char *out, int cap);
esp_err_t cfg_set_chosen_use(const char *use);
// #4466 -- what the app handed over the local setup link (prov.h): the network, the installation, the language ("" keeps
// the board's) and a use chosen in the app ("auto"); the owner's connection code is kept until the board presents it.
esp_err_t cfg_save_setup(const wifi_net_t *net, const char *url, const char *anon, const char *lang, const char *code);
// The connection code kept by the setup into [out]; false when none. It is forgotten once the server answered it.
bool cfg_setup_code(char *out, int cap);
void cfg_forget_setup_code(void);
