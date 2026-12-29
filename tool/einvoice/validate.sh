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
# A server that does not answer leaves out the samples that need its files and
# no other. <work-dir>/summary.md says per country and format what was
# validated, what was rejected and what was not validated, and why.
#
# Exit 0: at least one sample was validated and none was rejected; the title of
#         the summary and one notice for each country name what was left out.
# Exit 1: a sample was rejected, a file has another checksum than the pinned
#         one, nothing was validated at all, or (only with EINVOICE_DAYS) a
#         country was not validated for 7 days.
#
#   EINVOICE_DL_CACHE  a directory that keeps the downloads (optional)
#   EINVOICE_DAYS      the file with the last day each country was validated
#                      (optional; the daily run on master sets it)
#
# Needs java (17+), curl, unzip, xmllint, sha256sum (or shasum).
set -euo pipefail

samples=${1:?samples dir}
work=${2:?work dir}
mkdir -p "$work/dl" "$work/reports" "$work/xsd"
rm -f "$work/dl/files" "$work/samples.md" "$work/checks" "$work/summary.md"

sha() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# #3473 -- EINVOICE_DL_CACHE (optional) is a directory the workflow caches:
# a download is kept there under its pinned digest, so a warm cache asks no
# server (a release 504 or a slow national site cannot red the job), and the
# digest is checked on the cached copy as well.
cache=${EINVOICE_DL_CACHE:-}

# The hosts of the attempts that brought no file, one word for each attempt.
silent=""

# download <url> <file>: asks the server, twice at most. A server has two
# attempts in all, not two for each file: one that was silent twice is not asked
# again, so it costs 2 x 55 seconds and the pause, under two minutes. Without
# the file it answers 1 and writes the reason to <file>.missing.
download() {
  local url=$1 out=$2 host code
  host=${url#*://}
  host=${host%%/*}
  while :; do
    case "${silent:-}" in
      *" $host "*" $host "*)
        echo "$host did not answer in two attempts" >"$out.missing"
        return 1 ;;
      *" $host "*) sleep "${EINVOICE_RETRY_PAUSE_SECONDS:-5}" ;;
    esac
    if code=$(curl -fsSL --connect-timeout 20 --max-time 55 -w '%{http_code}' -o "$out.part" "$url"); then
      mv "$out.part" "$out"
      return 0
    fi
    rm -f "$out.part"
    # The server answered, only this file is gone: its other files are still asked for.
    case "$code" in
      404 | 410)
        echo "$host no longer has the file $url (HTTP $code)" >"$out.missing"
        return 1 ;;
    esac
    silent="${silent:-} $host "
  done
}

# fetch <url> <file> <sha256>
# A cached copy that fails its digest is deleted and downloaded again, so a
# corrupt entry heals. A file that did not come is no failure here: the samples
# that need it are left out (left_out, below). Other bytes than the pinned ones
# end the run red. Copies keep the time of the file, which is the day it was
# loaded; the list <directory of the file>/files names it for the summary.
fetch() {
  local url=$1 out=$2 want=$3 got from files
  files="$(dirname "$out")/files"
  from="loaded on $(date -u +%F), in this run"
  rm -f "$out.missing"
  if [ ! -f "$out" ] && [ -n "$cache" ] && [ -f "$cache/$want" ]; then
    cp -p "$cache/$want" "$out"
    from="from the cache, loaded on $(date -u -r "$out" +%F)"
    if [ "$(sha "$out")" != "$want" ]; then
      echo "the cached download of $url failed its checksum; downloading it again" >&2
      rm -f "$out" "$cache/$want"
      from="loaded on $(date -u +%F), in this run"
    fi
  fi
  if [ ! -f "$out" ] && ! download "$url" "$out"; then
    echo "| $url | missing: $(cat "$out.missing") |" >>"$files"
    return 0
  fi
  got=$(sha "$out")
  if [ "$got" != "$want" ]; then
    echo "::error::$url changed: sha256 $got, pinned $want" >&2
    exit 1
  fi
  echo "| $url | $from |" >>"$files"
  if [ -n "$cache" ] && [ ! -f "$cache/$want" ]; then
    mkdir -p "$cache"
    cp -p "$out" "$cache/$want"
    # Tells the workflow that its cache holds less than this directory now.
    if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "new_files=true" >>"$GITHUB_OUTPUT"; fi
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

if [ -f "$work/dl/bis.zip" ]; then unzip -qo "$work/dl/bis.zip" -d "$work/bis"; fi
if [ -f "$work/dl/xr.zip" ]; then
  unzip -qo "$work/dl/xr.zip" -d "$work/xr"
  # The CIUS-RO scenarios reuse the XRechnung bundle's UBL schema and CEN
  # schematron, so they run from that repository.
  cp "$(dirname "$0")/cius-ro-scenarios.xml" "$work/xr/cius-ro-scenarios.xml"
fi

# point <schema> <url> <local file>: the schemas import each other by absolute
# URL; this points the COPY of one at the pinned local file instead of the
# network (the pristine downloads stay as fetched, so a second run still matches
# its checksum).
point() {
  if [ ! -f "$work/dl/$1" ]; then return 0; fi
  cp "$work/dl/$1" "$work/xsd/$1"
  sed -i.bak "s#$2#$3#" "$work/xsd/$1"
}
point fpr12.xsd "$XMLDSIG" xmldsig.xsd
point fpr12-2027.xsd "$XMLDSIG" xmldsig.xsd
point fa3.xsd "$PLTYPES/StrukturyDanych_v10-0E.xsd" sd.xsd
point sd.xsd "$PLTYPES/ElementarneTypyDanych_v10-0E.xsd" et.xsd
point et.xsd "$PLTYPES/KodyKrajow_v10-0E.xsd" kk.xsd
for schema in xmldsig.xsd kk.xsd; do
  if [ -f "$work/dl/$schema" ]; then cp "$work/dl/$schema" "$work/xsd/"; fi
done

failed=0

# format_of <sample>: the country and the format a sample stands for, as the
# summary, the notices and the days name them. A new kind of sample needs its
# line here; until then it is counted under the last one, never dropped.
format_of() {
  case "${1#refused-}" in
    en16931-ubl*) echo "Every country, EN 16931 UBL" ;;
    en16931-cii*) echo "Every country, EN 16931 CII" ;;
    xrechnung*) echo "Germany, XRechnung" ;;
    peppol-bis*) echo "Peppol countries, Peppol BIS" ;;
    cius-ro*) echo "Romania, CIUS-RO" ;;
    factur-x*) echo "France, Factur-X" ;;
    fatturapa*) echo "Italy, FatturaPA" ;;
    ksef-fa3*) echo "Poland, FA(3)" ;;
    *) echo "A country without a name, $1" ;;
  esac
}

# verdict <ok|bad|out> <sample> <label> <result> [why]: the row of one check in
# the table of the samples, and its count for the table of the countries. ok: the
# validator said what it had to say; bad: it did not, the run is red; out: it
# could not be asked.
verdict() {
  echo "| $2 | $3 | $4 |" | tee -a "$work/samples.md"
  printf '%s\t%s\t%s\n' "$(format_of "$2")" "$1" "${5:-}" >>"$work/checks"
  if [ "$1" = bad ]; then failed=1; fi
}

# left_out <sample> <label> <file>...: true when one of the files the check
# needs is not there; the check is then written down as not validated.
left_out() {
  local sample=$1 label=$2 needed why=""
  shift 2
  for needed; do
    if [ "$needed" = xmllint ]; then
      if ! command -v xmllint >/dev/null; then why="xmllint is not installed"; fi
    elif [ ! -f "$work/dl/$needed" ]; then
      why=$(cat "$work/dl/$needed.missing")
    fi
    if [ -n "$why" ]; then
      verdict out "$sample" "$label" "not validated" "$why"
      return 0
    fi
  done
  return 1
}

# rules_of <scenario args...>: the archive the scenarios of a KoSIT call come
# from; its last argument is the directory that archive is unpacked in.
rules_of() { echo "$(basename "${!#}").zip"; }

kosit() { # kosit <sample> <label> <scenario args...>
  local sample=$1 label=$2; shift 2
  if left_out "$sample" "$label" kosit.jar "$(rules_of "$@")"; then return 0; fi
  if java -jar "$work/dl/kosit.jar" "$@" -o "$work/reports" \
      "$samples/$sample" >"$work/reports/$sample.log" 2>&1 &&
      grep -q 'Acceptable:  1' "$work/reports/$sample.log"; then
    verdict ok "$sample" "$label" accepted
  else
    verdict bad "$sample" "$label" REJECTED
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
# Goods sold to another country without VAT: inside the Union, there beside a service, out of it, and credit notes.
for way in union union-service export union-credit export-credit; do
  kosit "en16931-ubl-goods-$way.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (goods without VAT, $way)" -s "$work/xr/scenarios.xml" -r "$work/xr"
  kosit "en16931-cii-goods-$way.xml" "KoSIT 1.6.3, EN 16931 1.3.16 (goods without VAT, $way)" -s "$work/xr/scenarios.xml" -r "$work/xr"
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
    verdict bad "$1" "$2" "ACCEPTED, but it breaks $3"
  elif grep -qE -- "$3([^0-9]|$)" "$5"; then
    verdict ok "$1" "$2" "refused by $3, as it must be"
  else
    verdict bad "$1" "$2" "REFUSED FOR ANOTHER REASON than $3"
    tail -20 "$5"
  fi
}

kosit_refuses() { # kosit_refuses <sample> <label> <rule> <scenario args...>
  local sample=$1 label=$2 rule=$3 accepted=no findings; shift 3
  if left_out "$sample" "$label" kosit.jar "$(rules_of "$@")"; then return 0; fi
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
  if left_out "$sample.pdf" "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" mustang.jar; then continue; fi
  if mustang "$sample.pdf"; then
    verdict ok "$sample.pdf" "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" valid
    # The French CIUS (XP Z12-012, BR-FR) is reported as warnings by
    # Mustang; the sample is a French B2B document, so any one of them is
    # one a French platform refuses.
    if grep -qE 'ID BR-FR-' "$work/reports/$sample.log"; then
      verdict bad "$sample.pdf" "Mustang 2.26.0 (French CIUS, BR-FR)" REJECTED
      grep -oE 'ID BR-FR-[^]]+' "$work/reports/$sample.log" | sort -u
    else
      verdict ok "$sample.pdf" "Mustang 2.26.0 (French CIUS, BR-FR)" accepted
    fi
  else
    verdict bad "$sample.pdf" "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" INVALID
    cat "$work/reports/$sample.xml"
  fi
done

if ! left_out refused-factur-x.pdf "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" mustang.jar; then
  accepted=no
  if mustang refused-factur-x.pdf; then accepted=yes; fi
  refused refused-factur-x.pdf "Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931)" BR-CO-14 "$accepted" "$work/reports/refused-factur-x.xml"
fi
if ! left_out refused-factur-x-buyer.pdf "Mustang 2.26.0 (French CIUS, BR-FR)" mustang.jar; then
  # The French rules are warnings to Mustang, so naming one is the refusal here, as it is above.
  mustang refused-factur-x-buyer.pdf || true
  accepted=yes
  if grep -qE 'ID BR-FR-' "$work/reports/refused-factur-x-buyer.log"; then accepted=no; fi
  refused refused-factur-x-buyer.pdf "Mustang 2.26.0 (French CIUS, BR-FR)" BR-FR-12 "$accepted" "$work/reports/refused-factur-x-buyer.log"
fi

# files_of <schema>: what a check against this schema needs, the schemas it
# imports included.
files_of() {
  case "$(basename "$1")" in
    fa3.xsd) echo xmllint fa3.xsd sd.xsd et.xsd kk.xsd ;;
    *) echo xmllint "$(basename "$1")" xmldsig.xsd ;;
  esac
}

xsd() { # xsd <sample> <label> <schema>
  # shellcheck disable=SC2046 # one word for each file
  if left_out "$1" "$2" $(files_of "$3"); then return 0; fi
  if xmllint --noout --schema "$3" "$samples/$1" 2>"$work/reports/$1.xsd.log"; then
    verdict ok "$1" "$2" valid
  else
    verdict bad "$1" "$2" INVALID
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
  # shellcheck disable=SC2046 # one word for each file
  if left_out "$1" "$2" $(files_of "$4"); then return 0; fi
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

# How many days in a row a country may stay without a validation.
max_days=7

# counts: one line for each country and format, in the order they were checked:
# name, validated, rejected, not validated, and each reason once.
counts() {
  awk -F '\t' '
    !($1 in seen) { seen[$1] = 1; order[++rows] = $1 }
    { n[$1, $2]++ }
    $3 != "" && !(($1, $3) in told) { told[$1, $3] = 1; why[$1] = why[$1] (why[$1] == "" ? "" : "; ") $3 }
    END {
      for (i = 1; i <= rows; i++) {
        r = order[i]
        printf "%s\t%d\t%d\t%d\t%s\n", r, n[r, "ok"], n[r, "bad"], n[r, "out"], why[r]
      }
    }' "$work/checks"
}

# property <text>: a text as the title of an annotation, where a comma or a
# colon would end it.
property() { echo "$1" | sed -e 's/%/%25/g' -e 's/:/%3A/g' -e 's/,/%2C/g'; }

# Each line of the days file: country and format, the number of the day since
# 1970 (for the difference) and the same day as a date (for the reader). A
# country without a line starts today: a first run, or one whose history was
# lost, is not red for days nobody counted.
today=$(($(date -u +%s) / 86400))
today_text=$(date -u +%F)
checked=0 rejected="" missing=""
: >"$work/days"
: >"$work/countries.md"
while IFS=$'\t' read -r name ok bad out why; do
  checked=$((checked + ok + bad))
  if [ "$bad" -gt 0 ]; then rejected="${rejected:+$rejected; }$name"; fi
  day=$today day_text=$today_text
  if [ "$out" -gt 0 ]; then
    missing="${missing:+$missing; }$name"
    if [ -n "${EINVOICE_DAYS:-}" ] && [ -f "$EINVOICE_DAYS" ]; then
      IFS=$'\t' read -r day day_text < <(
        awk -F '\t' -v name="$name" -v none="$today"$'\t'"$today_text" \
          '$1 == name { print $2 "\t" $3; found = 1; exit } END { if (!found) print none }' "$EINVOICE_DAYS"
      )
    fi
    echo "::notice title=$(property "Not validated: $name")::$why ($out checks left out, $((ok + bad)) made)"
    if [ $((today - day)) -ge "$max_days" ]; then
      echo "::error title=$(property "Not validated for $((today - day)) days: $name")::the last day was $day_text; $why"
      why="$why; not validated since $day_text, $((today - day)) days"
      failed=1
    fi
  fi
  printf '%s\t%s\t%s\n' "$name" "$day" "$day_text" >>"$work/days"
  echo "| $name | $ok | $bad | $out | $why |" >>"$work/countries.md"
done < <(counts)

if [ -n "${EINVOICE_DAYS:-}" ]; then
  mkdir -p "$(dirname "$EINVOICE_DAYS")"
  cp "$work/days" "$EINVOICE_DAYS"
fi

if [ "$checked" = 0 ]; then
  title="nothing was validated"
  echo "::error::nothing was validated: no validator could be loaded"
  failed=1
else
  title="${rejected:+rejected: $rejected}${rejected:+${missing:+; }}${missing:+not validated: $missing}"
fi
{
  echo "## E-invoice validators: ${title:-every format was validated}"
  echo
  echo "| Country and format | Validated | Rejected | Not validated | Why |"
  echo "|---|---|---|---|---|"
  cat "$work/countries.md"
  echo
  echo "### Validators and schemas"
  echo
  echo "| File | Loaded |"
  echo "|---|---|"
  cat "$work/dl/files"
  echo
  echo "### Samples"
  echo
  echo "| Sample | Validator | Result |"
  echo "|---|---|---|"
  cat "$work/samples.md"
} >"$work/summary.md"
head -1 "$work/summary.md"

exit "$failed"
