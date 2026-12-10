// SPDX-License-Identifier: AGPL-3.0-or-later
#include "prov_pop.h"

void prov_pop_make(const uint8_t raw[8], char out[PROV_POP_LEN + 1]) {
    static const char sym[] = "abcdefghjkmnpqrstuvwxyz23456789";   // 31 symbols: 31^12 is about 2^59
    uint64_t v = 0;
    for (int i = 0; i < 8; i++) v = v << 8 | raw[i];
    for (int i = 0; i < PROV_POP_LEN; i++) {
        out[i] = sym[v % 31];
        v /= 31;
    }
    out[PROV_POP_LEN] = 0;
}
