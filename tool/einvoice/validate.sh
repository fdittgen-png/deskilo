#!/usr/bin/env bash
# Copyright (c) 2026 Florian DITTGEN
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #2358 — runs the OFFICIAL validators on one sample per e-invoice format,
# and on one broken sample per validator, which must be refused by the rule
# it breaks: a validator that cannot refuse proves nothing by accepting.
#
#   tool/einvoice/validate.sh <samples-dir> <work-dir>
#
# The samples come from test/features/money/einvoice_samples_test.dart
# (EINVOICE_SAMPLES_DIR). Every validator is fetched at a pinned version
# and checked against its SHA-256 before it runs, so a green job means
# "these bytes passed THAT validator", not "something passed something".
#
#   KoSIT validator + XRechnung configuration — EN 16931 UBL and CII
#     (the CEN schematron), XRechnung 3.0 (UBL)
#   KoSIT validator + Peppol BIS configuration — Peppol BIS Billing 3.0
#   KoSIT validator + tool/einvoice/cius-ro-scenarios.xml — CIUS-RO: the
#     UBL schema and the CEN schematron. ANAF publishes its own CIUS-RO
#     rules behind a web service only; those are not run here.
#   Mustang — Factur-X: PDF/A-3 (veraPDF), the embedded XML, the
#     Factur-X/ZUGFeRD schematron and the French CIUS (BR-FR), which
#     Mustang reports as warnings and this script treats as refusals
#   xmllint + the SdI schemas — FatturaPA FPR12 1.2.3, valid until 10 January
#     2027, and 1.2.4, valid from the day after: every sample passes both, but
#     the one with the regime of art. 86 (RF21), which only the second knows
#   xmllint + the KSeF schema — FA(3)
#
# Needs java (17+), curl, unzip, xmllint, sha256sum (or shasum).
set -euo pipefail

samples=${1:?samples dir}
work=${2:?work dir}
mkdir -p "$work/dl" "$work/reports" "$work/xsd"

sha() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# #3473 -- EINVOICE_DL_CACHE (optional) is a directory the workflow caches:
# a download is kept there under its pinned digest, so a warm cache asks no
# server (a release 504 or a slow national site cannot red the job), and the
# digest is checked on the cached copy as well.
cache=${EINVOICE_DL_CACHE:-}

# fetch <url> <file> <sha256>
# A cached copy that fails its digest is deleted and downloaded again: a cache
# key is immutable, so a corrupt entry must heal, never fail the job for good.
fetch() {
  local url=$1 out=$2 want=$3
  if [ ! -f "$out" ] && [ -n "$cache" ] && [ -f "$cache/$want" ]; then
    cp "$cache/$want" "$out"
    if [ "$(sha "$out")" != "$want" ]; then
      echo "the cached download of $url failed its checksum; downloading it again" >&2
      rm -f "$out" "$cache/$want"
    fi
  fi
  if [ ! -f "$out" ]; then
    # #3663 -- after its retries a download that never answers is NOT a failed
    # validation: exit 3 says "the validator did not answer", which the
    # workflow reports as a notice (nothing was validated this time), never as
    # a red check against the change.
    curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors --max-time 120 -o "$out" "$url" || {
      echo "::notice::$url did not answer after its retries: nothing was validated against it this time" >&2
      exit 3
    }
  fi
  local got
  got=$(sha "$out")
  if [ "$got" != "$want" ]; then
    echo "::error::$url changed: sha256 $got, pinned $want" >&2
    exit 1
  fi
  if [ -n "$cache" ] && [ ! -f "$cache/$want" ]; then
    mkdir -p "$cache"
    cp "$out" "$cache/$want"
  fi
}

KOSIT=https://github.com/itplr-kosit/validator/releases/download/v1.6.3/validator-1.6.3-standalone.jar
XR=https://github.com/itplr-kosit/validator-configuration-xrechnung/releases/download/v2026-08-31/xrechnung-3.0.2-validator-configuration-2026-08-31.zip
BIS=https://github.com/itplr-kosit/validator-configuration-bis/releases/download/release-3.0.21/validation-configuration-bis-3.0.21.zip
MUSTANG=https://repo1.maven.org/maven2/org/mustangproject/Mustang-CLI/2.26.0/Mustang-CLI-2.26.0.jar
FPR12=https://www.fatturapa.gov.it/export/documenti/fatturapa/v1.4/Schema_VFPR12_v1.2.3.xsd
FPR12_2027=https://www.fatturapa.gov.it/export/documenti/fatturapa/v1.5/Schema_VFPR12_v1.2.4.xsd
XMLDSIG=http://www.w3.org/TR/2002/REC-xmldsig-core-20020212/xmldsig-core-schema.xsd
FA3=https://crd.gov.pl/wzor/2025/06/25/13775/schemat.xsd
PLTYPES=http://crd.gov.pl/xml/schematy/dziedzinowe/mf/2022/01/05/eD/DefinicjeTypy

fetch "$KOSIT" "$work/dl/kosit.jar" 799e64befca97d4080e03608c80b85dd5a5ecc5f4ae4f35d1116ec2855b9a7c9
fetch "$XR" "$work/dl/xr.zip" 2530cd107c414511c5d0462ec10f886910395abfca820db82e83d70bf01221a8
fetch "$BIS" "$work/dl/bis.zip" 399395de5f6240a76ccc5751e4ee9dd329e37f5f7cfe4ee5c93188294ce8cd68
fetch "$MUSTANG" "$work/dl/mustang.jar" 42d7868cb68264874a7b8cab4c3587b03b23ccc7cd72373da917f66758bb9736
fetch "$FPR12" "$work/dl/fpr12.xsd" 152944f6eef9f5d69ef6e955ee173b32142b00a8c1c5222fc97dfab5910e8a8c
fetch "$FPR12_2027" "$work/dl/fpr12-2027.xsd" 0b238434b0ad24c4cfc543afd6d1adcabc5978cdeab0b4235b0bc72f748e7b31
fetch "$XMLDSIG" "$work/dl/xmldsig.xsd" 35cf8197da812c85e40d57891b35c94187569ed474a2dac813ce5090dafcd35c
fetch "$FA3" "$work/dl/fa3.xsd" b646b6b525f51adf1bb2545f111fc8ca6e7aa6dd2f98948f1667d3695c06d958
fetch "$PLTYPES/StrukturyDanych_v10-0E.xsd" "$work/dl/sd.xsd" 1137ce6e3c11c2b9ef3f05e4e72d6dcd6b4fa94908ea558f2ba15de0259bb2aa
fetch "$PLTYPES/ElementarneTypyDanych_v10-0E.xsd" "$work/dl/et.xsd" 8a531cb181d3e298d11b28766655ae91fee2d7851440095932ffc82137ed2be1
fetch "$PLTYPES/KodyKrajow_v10-0E.xsd" "$work/dl/kk.xsd" 1d41a1b3184188f2d20a51d3afde26204dda182ec5dacf018204dcc9870dc644

unzip -qo "$work/dl/xr.zip" -d "$work/xr"
unzip -qo "$work/dl/bis.zip" -d "$work/bis"
# The CIUS-RO scenarios reuse the XRechnung bundle's UBL schema and CEN
# schematron, so they run from that repository.
cp "$(dirname "$0")/cius-ro-scenarios.xml" "$work/xr/cius-ro-scenarios.xml"

# The schemas import each other by absolute URL; point COPIES of them at
# the pinned local files instead of the network (the pristine downloads
# stay as fetched, so a second run still matches its checksum).
cp "$work"/dl/*.xsd "$work/xsd/"
sed -i.bak "s#$XMLDSIG#xmldsig.xsd#" "$work/xsd/fpr12.xsd" "$work/xsd/fpr12-2027.xsd"
sed -i.bak "s#$PLTYPES/StrukturyDanych_v10-0E.xsd#sd.xsd#" "$work/xsd/fa3.xsd"
sed -i.bak "s#$PLTYPES/ElementarneTypyDanych_v10-0E.xsd#et.xsd#" "$work/xsd/sd.xsd"
sed -i.bak "s#$PLTYPES/KodyKrajow_v10-0E.xsd#kk.xsd#" "$work/xsd/et.xsd"

failed=0
report() { echo "$1" | tee -a "$work/summary.md"; }
report "| Sample | Validator | Result |"
report "|---|---|---|"

kosit() { # kosit <sample> <label> <scenario args...>
  local sample=$1 label=$2; shift 2
  if java -jar "$work/dl/kosit.jar" "$@" -o "$work/reports" \
      "$samples/$sample" >"$work/reports/$sample.log" 2>&1 &&
      grep -q 'Acceptable:  1' "$work/reports/$sample.log"; then
    report "| $sample | $label | accepted |"
  else
    report "| $sample | $label | REJECTED |"
    failed=1
    grep -oE 'id="[^"]*"[^>]*level="(error|fatal)"[^>]*>[^<]{0,200}' \
      "$work/reports/${sample%.xml}-report.xml" 2>/dev/null | head -20 || true
    tail -20 "$work/reports/$sample.log"
  fi
}

kosit en16931-ubl.xml "KoSIT 1.6.3, EN 16931 1.3.16" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-cii.xml "KoSIT 1.6.3, EN 16931 1.3.16" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-ubl-measured.xml "KoSIT 1.6.3, EN 16931 1.3.16 (a measured line, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-cii-measured.xml "KoSIT 1.6.3, EN 16931 1.3.16 (a measured line, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-ubl-credit-note.xml "KoSIT 1.6.3, EN 16931 1.3.16 (its credit note, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-cii-credit-note.xml "KoSIT 1.6.3, EN 16931 1.3.16 (its credit note, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-ubl-gross.xml "KoSIT 1.6.3, EN 16931 1.3.16 (a price entered gross, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit en16931-cii-gross.xml "KoSIT 1.6.3, EN 16931 1.3.16 (a price entered gross, #4162)" -s "$work/xr/scenarios.xml" -r "$work/xr"
# A deposit invoice (type 386), the final invoice that takes it off, its credit note, and one of a total of zero.
for of in deposit deposit-final deposit-credit-note deposit-credit-note-zero deposit-rate-change deposit-rate-change-credit-note deposit-new-rate-whole deposit-received-before; do
  kosit "en16931-ubl-$of.xml" "KoSIT 1.6.3, EN 16931 1.3.16 ($of)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "en16931-cii-$of.xml" "KoSIT 1.6.3, EN 16931 1.3.16 ($of)" -s "$work/xr/scenarios.xml" -r "$work/xr"
done
# A credit note without VAT for each reason the VAT is missing, and one beside taxed lines.
for why in small exempt outside reverse world mixed; do
  kosit "en16931-ubl-no-vat-credit-$why.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (a credit note without VAT, $why)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "en16931-cii-no-vat-credit-$why.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (a credit note without VAT, $why)" -s "$work/xr/scenarios.xml" -r "$work/xr"
done
kosit xrechnung.xml "KoSIT 1.6.3, XRechnung 3.0.2" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit xrechnung-deposit-new-rate-whole.xml "KoSIT 1.6.3, XRechnung 3.0.2 (a rate below zero)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit xrechnung-deposit-received-before.xml "KoSIT 1.6.3, XRechnung 3.0.2 (the day the money came in)" -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit peppol-bis.xml "KoSIT 1.6.3, Peppol BIS 3.0.21" -s "$work/bis/scenarios.xml" -r "$work/bis"
kosit cius-ro.xml "KoSIT 1.6.3, UBL 2.1 + EN 16931 1.3.16" -s "$work/xr/cius-ro-scenarios.xml" -r "$work/xr"
# The payment means code of each agreed method (48 card, 10 cash, 68 online wallet), in every profile that states one.
for paid in card cash wallet; do
  kosit "en16931-ubl-$paid.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (paid by $paid)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "en16931-cii-$paid.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (paid by $paid)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "xrechnung-$paid.xml" "KoSIT 1.6.3, XRechnung 3.0.2 (paid by $paid)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "peppol-bis-$paid.xml" "KoSIT 1.6.3, Peppol BIS 3.0.21 (paid by $paid)" -s "$work/bis/scenarios.xml" -r "$work/bis"
  kosit "cius-ro-$paid.xml" "KoSIT 1.6.3, UBL 2.1 + EN 16931 1.3.16 (paid by $paid)" -s "$work/xr/cius-ro-scenarios.xml" -r "$work/xr"
done

# refused <sample> <label> <rule> <accepted: yes|no> <findings>: the row of a sample that must not pass. A refusal for
# another reason than the rule the sample breaks is no proof that the rule is checked.
refused() {
  if [ "$4" = yes ]; then
    report "| $1 | $2 | ACCEPTED, but it breaks $3 |"
    failed=1
  elif grep -qE -- "$3([^0-9]|$)" "$5"; then
    report "| $1 | $2 | refused by $3, as it must be |"
  else
    report "| $1 | $2 | REFUSED FOR ANOTHER REASON than $3 |"
    failed=1
    tail -20 "$5"
  fi
}

kosit_refuses() { # kosit_refuses <sample> <label> <rule> <scenario args...>
  local sample=$1 label=$2 rule=$3 accepted=no findings; shift 3
  java -jar "$work/dl/kosit.jar" "$@" -o "$work/reports" "$samples/$sample" >"$work/reports/$sample.log" 2>&1 || true
  if grep -q 'Acceptable:  1' "$work/reports/$sample.log"; then accepted=yes; fi
  # Only what the validator calls an error counts: a rule named in a warning refuses nothing.
  findings="$work/reports/$sample.findings"
  grep -oE '<[a-z]*:?message [^>]*level="(error|fatal)"[^>]*>' "$work/reports/${sample%.xml}-report.xml" >"$findings" 2>/dev/null || true
  refused "$sample" "$label" "$rule" "$accepted" "$findings"
}

kosit_refuses refused-en16931-ubl.xml "KoSIT 1.6.3, EN 16931 1.3.16" BR-CO-14 -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit_refuses refused-en16931-cii.xml "KoSIT 1.6.3, EN 16931 1.3.16" BR-CO-14 -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit_refuses refused-xrechnung.xml "KoSIT 1.6.3, XRechnung 3.0.2" BR-CO-14 -s "$work/xr/scenarios.xml" -r "$work/xr"
kosit_refuses refused-peppol-bis.xml "KoSIT 1.6.3, Peppol BIS 3.0.21" BR-CO-14 -s "$work/bis/scenarios.xml" -r "$work/bis"
kosit_refuses refused-cius-ro.xml "KoSIT 1.6.3, UBL 2.1 + EN 16931 1.3.16" BR-CO-14 -s "$work/xr/cius-ro-scenarios.xml" -r "$work/xr"

# mustang <file.pdf>: Mustang's reports of the file; answers whether it calls
# it valid. It prints its verdict as XML on stdout; the LAST summary is the
# document's (PDF part, XML part, then the whole).
mustang() {
  java -Xmx1g -jar "$work/dl/mustang.jar" --action validate --no-notices \
    --source "$samples/$1" >"$work/reports/${1%.pdf}.xml" 2>"$work/reports/${1%.pdf}.log" || true
  [ "$(grep -oE '<summary status="[a-z]+"' "$work/reports/${1%.pdf}.xml" | tail -1)" = '<summary status="valid"' ]
}

for sample in factur-x factur-x-credit-note factur-x-no-vat-credit; do
  if mustang "$sample.pdf"; then
    report "| $sample.pdf | Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931) | valid |"
    # The French CIUS (XP Z12-012, BR-FR) is reported as warnings by
    # Mustang; the sample is a French B2B document, so any one of them is
    # one a French platform refuses.
    if grep -qE 'ID BR-FR-' "$work/reports/$sample.log"; then
      report "| $sample.pdf | Mustang 2.26.0 (French CIUS, BR-FR) | REJECTED |"
      grep -oE 'ID BR-FR-[^]]+' "$work/reports/$sample.log" | sort -u
      failed=1
    else
      report "| $sample.pdf | Mustang 2.26.0 (French CIUS, BR-FR) | accepted |"
    fi
  else
    report "| $sample.pdf | Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931) | INVALID |"
    failed=1
    cat "$work/reports/$sample.xml"
  fi
done

accepted=no
if mustang refused-factur-x.pdf; then accepted=yes; fi
refused refused-factur-x.pdf "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" BR-CO-14 "$accepted" "$work/reports/refused-factur-x.xml"
# The French rules are warnings to Mustang, so naming one is the refusal here, as it is above.
mustang refused-factur-x-buyer.pdf || true
accepted=yes
if grep -qE 'ID BR-FR-' "$work/reports/refused-factur-x-buyer.log"; then accepted=no; fi
refused refused-factur-x-buyer.pdf "Mustang 2.26.0 (French CIUS, BR-FR)" BR-FR-12 "$accepted" "$work/reports/refused-factur-x-buyer.log"

xsd() { # xsd <sample> <label> <schema>
  if xmllint --noout --schema "$3" "$samples/$1" 2>"$work/reports/$1.xsd.log"; then
    report "| $1 | $2 | valid |"
  else
    report "| $1 | $2 | INVALID |"
    failed=1
    cat "$work/reports/$1.xsd.log"
  fi
}

# An Italian sample against the schema of each side of 11 January 2027: a file
# written before that day can be sent after it.
sdi() { # sdi <sample> <what it is>
  xsd "$1" "SdI schema FPR12 1.2.3 ($2)" "$work/xsd/fpr12.xsd"
  xsd "$1" "SdI schema FPR12 1.2.4 ($2)" "$work/xsd/fpr12-2027.xsd"
}

sdi fatturapa.xml "an invoice"
sdi fatturapa-when-paid.xml "VAT that is settled when it is paid"
xsd ksef-fa3.xml "KSeF schema FA(3) 1-0E" "$work/xsd/fa3.xsd"
sdi fatturapa-measured.xml "a measured line, #4162"
xsd ksef-fa3-measured.xml "KSeF schema FA(3) 1-0E (a measured line, #4162)" "$work/xsd/fa3.xsd"
sdi fatturapa-credit-note.xml "its TD04 credit note, #4162"
xsd ksef-fa3-credit-note.xml "KSeF schema FA(3) 1-0E (its KOR correction, #4162)" "$work/xsd/fa3.xsd"
sdi fatturapa-gross.xml "a price entered gross, #4162"
# The national code of each agreed method: SdI's list has none for an online wallet, KSeF names the wallet in words.
for paid in card cash; do
  sdi "fatturapa-$paid.xml" "paid by $paid"
done
for paid in card cash wallet; do
  xsd "ksef-fa3-$paid.xml" "KSeF schema FA(3) 1-0E (paid by $paid)" "$work/xsd/fa3.xsd"
done

# Work on buildings abroad for a customer at home, one in the Union and one outside it.
for buyer in home eu world; do
  sdi "fatturapa-abroad-$buyer.xml" "a building abroad, customer: $buyer"
  xsd "ksef-fa3-abroad-$buyer.xml" "KSeF schema FA(3) 1-0E (a building abroad, customer: $buyer)" "$work/xsd/fa3.xsd"
done

# A credit note without VAT; outside the scope a business has no VAT number, which both formats ask for.
for why in small exempt reverse world mixed; do
  sdi "fatturapa-no-vat-credit-$why.xml" "a TD04 without VAT, $why"
  xsd "ksef-fa3-no-vat-credit-$why.xml" "KSeF schema FA(3) 1-0E (a KOR without VAT, $why)" "$work/xsd/fa3.xsd"
done

xsd_refuses() { # xsd_refuses <sample> <label> <element> <schema>
  local accepted=no
  if xmllint --noout --schema "$4" "$samples/$1" 2>"$work/reports/$1.xsd.log"; then accepted=yes; fi
  refused "$1" "$2" "$3" "$accepted" "$work/reports/$1.xsd.log"
}

for schema in fpr12 fpr12-2027; do
  xsd_refuses refused-fatturapa.xml "SdI schema $schema" Imposta "$work/xsd/$schema.xsd"
done
# An association under art. 86: a file made until 10 January states the ordinary flat rate and passes both schemas.
sdi fatturapa-associations-before.xml "art. 86, made on 10 January 2027"
xsd fatturapa-associations.xml "SdI schema FPR12 1.2.4 (art. 86, made on 11 January 2027)" "$work/xsd/fpr12-2027.xsd"
xsd_refuses fatturapa-associations.xml "SdI schema FPR12 1.2.3 (art. 86, made on 11 January 2027)" RF21 "$work/xsd/fpr12.xsd"
xsd_refuses refused-ksef-fa3.xml "KSeF schema FA(3) 1-0E" P_14_1 "$work/xsd/fa3.xsd"

exit $failed
