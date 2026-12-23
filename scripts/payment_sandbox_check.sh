#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #1637 — the TEST-MODE runner. One invoice, issued by the backend's own
# function to a customer made for the run, and one real Checkout Session in a
# developer's Stripe TEST account that pays it: opened by the
# create-payment-order function DEPLOYED on a DISPOSABLE backend the
# developer names, paid by hand with a test card, settled by that backend's
# deployed stripe-webhook, read back from its ledger and from the invoice:
# the part applied, what is still due, and one credit after the provider was
# asked to send its last notification again. It runs on explicit invocation only — never CI, never Demo —
# and records what happened as a dated evidence record in the #1634 shape
# (docs/product/evidence/), so `provider_sandbox` is a claim with a sha,
# a date and the component fingerprint behind it, or it is `unverified`.
#
#   STRIPE_TEST_SECRET_KEY=sk_test_… STRIPE_TEST_WEBHOOK_SECRET=whsec_… \
#   SANDBOX_URL=https://<ref>.supabase.co SANDBOX_ANON_KEY=… \
#   SANDBOX_SERVICE_ROLE_KEY=… SANDBOX_DB_URL=postgresql://… \
#   bash scripts/payment_sandbox_check.sh --provider stripe --backend <ref>
#
# Refused by construction, before any request leaves:
#   * a live key (sk_live_, rk_live_, pk_live_) — by prefix;
#   * a backend not named on the command line, or one the repository ships
#     as a default (every *.supabase.co host cited under lib/);
#   * a provider without a test-mode flow here (`unsupported`);
#   * a missing prerequisite (`not_run`) — never a pass. A setting of the
#     backend that is missing is one too: test payments switched off
#     (DESKILO_ALLOW_TEST_PAYMENTS), or a scheduled recovery of open payments
#     that has not answered within a day.
# Exit codes: 0 pass · 1 fail · 2 refused · 3 not_run / unsupported.
# No secret is persisted: the record carries the sha, the date, the
# fingerprint, the outcome and the API version the account answered with;
# keys, webhook secrets and tokens are redacted from everything printed.
# The record and the fingerprint are the ones tool/capability_evidence.dart
# validates; the JSON line printed at the end is what capabilities.json
# takes verbatim.
#
# #1638 — PayPal: the SANDBOX origin only (api-m.sandbox.paypal.com), bound
# by the endpoint and not by the credential's shape; a PAYPAL_API_BASE
# pointing anywhere else is refused. The buyer approves in the browser
# with a sandbox buyer account; the deployed webhook captures and settles.
#   PAYPAL_SANDBOX_CLIENT_ID=… PAYPAL_SANDBOX_SECRET=… PAYPAL_SANDBOX_WEBHOOK_ID=… \
#   … bash scripts/payment_sandbox_check.sh --provider paypal --backend <ref>
#
# #1639 — Mollie and Wero: a `test_` key only (live_ is refused). Wero is
# checked against the methods the test profile actually offers; absent,
# the run is `unsupported`, never a pass and never a real payment.
#   MOLLIE_TEST_API_KEY=test_… … --provider mollie|wero --backend <ref>
#
# --amount <minor units> pays that part of the invoice through the provider.
# The server takes an online payment only for what an invoice still owes, so
# the other part is recorded first, as a payment received by hand.
#
# --backend local rehearses this runner on the stack of this machine, with a
# stand-in for the provider (scripts/edge_payment_check.sh --settle
# sandbox_runner): loopback addresses only, and its record stays under build/
# because it proves the runner and says nothing about a provider.
set -uo pipefail

redact() {
  # No \b: BSD sed has none, and a key is a key wherever it stands.
  sed -E 's/(sk|rk|pk)_(live|test)_[A-Za-z0-9]+/\1_\2_[redacted]/g;
          s/whsec_[A-Za-z0-9_]+/whsec_[redacted]/g;
          s/(test|live)_[A-Za-z0-9]{12,}/\1_[redacted]/g;
          s/eyJ[A-Za-z0-9_-]{16,}/[token redacted]/g;
          s#postgres(ql)?://[^ ]+#postgres://[redacted]#g'
}

main() {
PROVIDER=""; BACKEND=""; AMOUNT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --provider) PROVIDER="${2:-}"; shift 2 ;;
    --backend) BACKEND="${2:-}"; shift 2 ;;
    --amount) AMOUNT="${2:-}"; shift 2 ;;
    *) echo "usage: $0 --provider <stripe|paypal|mollie|wero> --backend <project ref|local> [--amount <minor units>]"; exit 2 ;;
  esac
done
[ -n "$PROVIDER" ] && [ -n "$BACKEND" ] || { echo "refused: name the provider AND the disposable backend"; exit 2; }
# The invoice the run issues, tax included.
INVOICE_CENTS=1200
[ -n "$AMOUNT" ] || AMOUNT=$INVOICE_CENTS
[[ "$AMOUNT" =~ ^[1-9][0-9]*$ ]] && [ "$AMOUNT" -le "$INVOICE_CENTS" ] \
  || { echo "refused: --amount is a whole number of minor units, up to the $INVOICE_CENTS of the invoice"; exit 2; }

SHA=$(git rev-parse HEAD)
DATE=$(date -u +%F)
ID="payments.$PROVIDER"
RECORD="docs/product/evidence/$ID-sandbox-$DATE.md"
SCOPE="provider_sandbox"
CLAIM="the provider's TEST environment and a disposable backend, never a stub."
if [ "$BACKEND" = "local" ]; then
  RECORD="build/payment_sandbox/$ID-local-$DATE.md"
  SCOPE="local_rehearsal"
  CLAIM="this machine's stack and a stand-in for the provider: it proves the runner, not the provider."
fi
CAPABILITY_COMPONENT=$(python3 -c '
import json, sys
for c in json.load(open("docs/product/capabilities.json"))["capabilities"]:
    if c["id"] == sys.argv[1]: print(" ".join(c["component"]))' "$ID")
[ -n "$CAPABILITY_COMPONENT" ] || { echo "refused: $ID is not in docs/product/capabilities.json"; exit 2; }

# The component's version, exactly as tool/capability_evidence/render.dart
# computes it: every file under the component paths, sorted, path then bytes.
fingerprint() {
  local files
  files=$(for p in $CAPABILITY_COMPONENT; do
    if [ -d "$p" ]; then find "$p" -type f; else echo "$p"; fi
  done | LC_ALL=C sort)
  { for f in $files; do printf '%s\n' "$f"; cat "$f"; done; } | shasum -a 256 | cut -c1-12
}
FINGERPRINT=$(fingerprint)

# record <outcome pass|fail|skipped> <result> <detail...>
record() {
  local outcome="$1" result="$2"; shift 2
  mkdir -p "$(dirname "$RECORD")"
  {
    echo "# $ID — $PROVIDER test-mode run"
    echo
    echo "A dated record for the \`$SCOPE\` scope of \`$ID\` (#1634, #1637):"
    echo "$CLAIM"
    echo
    echo "scope: $SCOPE"
    echo "capability: $ID"
    echo "sha: $SHA"
    echo "date: $DATE"
    echo "outcome: $outcome"
    echo "result: $result"
    echo "fingerprint: $FINGERPRINT"
    echo "provider: $PROVIDER (test mode)"
    echo "api_version: ${API_VERSION:-n/a}"
    echo "runner: scripts/payment_sandbox_check.sh"
    echo
    echo "$*"
  } > "$RECORD"
  echo "record: $RECORD ($outcome / $result)"
  [ "$SCOPE" = "provider_sandbox" ] || return 0
  echo "capabilities.json evidence entry:"
  printf '{"scope": "provider_sandbox", "ref": "%s", "sha": "%s", "date": "%s", "outcome": "%s", "fingerprint": "%s"}\n' \
    "$RECORD" "${SHA:0:12}" "$DATE" "$outcome" "$FINGERPRINT"
}

# not_run <what is missing>: the run ends without a verdict on the provider or the backend.
not_run() {
  record skipped not_run "Not run: missing $*. Nothing was paid and nothing is claimed."
  echo "not_run: missing $*"
  exit 3
}

case "$PROVIDER" in
  stripe|paypal|mollie|wero) ;;
  *) record skipped unsupported "No test-mode flow exists for $PROVIDER in this runner; nothing was exercised."; exit 3 ;;
esac

# ── refusals ──────────────────────────────────────────────────────────
case "${STRIPE_TEST_SECRET_KEY:-}" in
  sk_live_*|rk_live_*|pk_live_*) echo "refused: a LIVE key was given; this runner takes test keys only"; exit 2 ;;
esac
case "${MOLLIE_TEST_API_KEY:-}" in
  live_*) echo "refused: a LIVE Mollie key was given; this runner takes test_ keys only"; exit 2 ;;
esac
PAYPAL_SANDBOX_ORIGIN="https://api-m.sandbox.paypal.com"
case "${PAYPAL_API_BASE:-$PAYPAL_SANDBOX_ORIGIN}" in
  "$PAYPAL_SANDBOX_ORIGIN") ;;
  *) echo "refused: PAYPAL_API_BASE is not the PayPal sandbox origin"; exit 2 ;;
esac
for host in $(grep -rhoE '[a-z]{20}\.supabase\.co' lib | sort -u); do
  [ "$host" = "$BACKEND.supabase.co" ] && { echo "refused: $BACKEND is a backend the app ships as a default, not a disposable one"; exit 2; }
done
STRIPE_API="https://api.stripe.com"
if [ "$BACKEND" = "local" ]; then
  [ "$PROVIDER" = "stripe" ] || { echo "refused: the local rehearsal has a stand-in for stripe only"; exit 2; }
  STRIPE_API="${STRIPE_API_BASE:-}"
  for address in "${SANDBOX_URL:-}" "$STRIPE_API"; do
    [[ "$address" =~ ^http://127\.0\.0\.1:[0-9]+$ ]] \
      || { echo "refused: a local rehearsal takes SANDBOX_URL and STRIPE_API_BASE on 127.0.0.1 only"; exit 2; }
  done
else
  case "${SANDBOX_URL:-}" in
    "") ;;
    "https://$BACKEND.supabase.co"|"https://$BACKEND.supabase.co/") ;;
    *) echo "refused: SANDBOX_URL is not the backend named on the command line ($BACKEND)"; exit 2 ;;
  esac
fi

# ── prerequisites: absent means not_run ───────────────────────────────
missing=""
case "$PROVIDER" in
  stripe) PROVIDER_VARS="STRIPE_TEST_SECRET_KEY STRIPE_TEST_WEBHOOK_SECRET" ;;
  paypal) PROVIDER_VARS="PAYPAL_SANDBOX_CLIENT_ID PAYPAL_SANDBOX_SECRET PAYPAL_SANDBOX_WEBHOOK_ID" ;;
  mollie|wero) PROVIDER_VARS="MOLLIE_TEST_API_KEY" ;;
esac
for v in $PROVIDER_VARS SANDBOX_URL SANDBOX_ANON_KEY SANDBOX_SERVICE_ROLE_KEY SANDBOX_DB_URL; do
  [ -n "${!v:-}" ] || missing="$missing $v"
done
for tool in curl psql python3; do command -v "$tool" >/dev/null || missing="$missing $tool"; done
if [ -n "$missing" ]; then
  not_run "${missing# }"
fi
case "$PROVIDER" in
  stripe)
    case "$STRIPE_TEST_SECRET_KEY" in sk_test_*|rk_test_*) ;; *) echo "refused: the key is neither sk_test_ nor rk_test_"; exit 2 ;; esac ;;
  mollie|wero)
    case "$MOLLIE_TEST_API_KEY" in test_*) ;; *) echo "refused: the Mollie key is not a test_ key"; exit 2 ;; esac
    # The profile says which methods its TEST mode offers. Wero absent is
    # `unsupported`: a generic Mollie success proves nothing about Wero.
    methods=$(curl -s "https://api.mollie.com/v2/methods?testmode=true&amount%5Bvalue%5D=1.00&amount%5Bcurrency%5D=EUR" \
      -H "Authorization: Bearer $MOLLIE_TEST_API_KEY" | python3 -c 'import json,sys
try: print(" ".join(m["id"] for m in json.load(sys.stdin)["_embedded"]["methods"]))
except Exception: print("")')
    [ -n "$methods" ] || { echo "refused: the Mollie test profile did not answer with its methods"; exit 2; }
    if [ "$PROVIDER" = "wero" ] && ! printf ' %s ' "$methods" | grep -q ' wero '; then
      record skipped unsupported "Wero is not offered by this Mollie test profile (methods: $methods). Nothing was paid; Wero stays unverified."
      exit 3
    fi
    API_VERSION="mollie v2; methods: $methods" ;;
  paypal)
    # The credential must be accepted by the SANDBOX origin: a live pair is
    # refused there, whatever its shape.
    code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$PAYPAL_SANDBOX_ORIGIN/v1/oauth2/token" \
      -u "$PAYPAL_SANDBOX_CLIENT_ID:$PAYPAL_SANDBOX_SECRET" -d grant_type=client_credentials)
    [ "$code" = "200" ] || { echo "refused: the PayPal sandbox did not accept these credentials ($code)"; exit 2; }
    API_VERSION="paypal orders v2 (sandbox)" ;;
esac

# ── the run ───────────────────────────────────────────────────────────
WORK="$(mktemp -d -t deskilo-sandbox-XXXXXX)"
json() { python3 -c "import json,sys; print(json.load(sys.stdin)$1)"; }
sql() { psql "$SANDBOX_DB_URL" -v ON_ERROR_STOP=1 -At -c "$1"; }
RUN="$(date +%s)"
# as_user <user id> <statement>: the statement's last value, answered as that signed-in user.
as_user() {
  sql "select set_config('request.jwt.claims', json_build_object('sub', '$1', 'role', 'authenticated')::text, true); $2" | tail -1
}
# a_password: a new password no one can work out, with every kind of character a backend may ask for.
a_password() { python3 -c 'import secrets; print(secrets.token_urlsafe(32) + "aA1!")'; }
# auth_admin <method> <path below /auth/v1>: the status of an admin request; its body comes from stdin, so that no
# password stands in a process list.
auth_admin() {
  curl -s -o /dev/null -w '%{http_code}' -X "$1" "$SANDBOX_URL/auth/v1/$2" \
    -H "apikey: $SANDBOX_SERVICE_ROLE_KEY" -H "Authorization: Bearer $SANDBOX_SERVICE_ROLE_KEY" \
    -H 'Content-Type: application/json' --data-binary @-
}
# retire <user id>: takes the account away. One that an issued invoice names stays, with a password nobody has and no session.
retire() {
  if [ -z "${INVOICE:-}" ] && [ "$(auth_admin DELETE "admin/users/$1" <<<'{}')" = "200" ]; then return 0; fi
  [ "$(printf '{"password":"%s"}' "$(a_password)" | auth_admin PUT "admin/users/$1")" = "200" ] || return 1
  # The admin API ends sessions by the token of one of them; only the payer has signed in.
  if [ "$1" = "${PAYER:-}" ] && [ -n "${JWT:-}" ]; then
    curl -s -o /dev/null -X POST "$SANDBOX_URL/auth/v1/logout?scope=global" -H "apikey: $SANDBOX_ANON_KEY" -H "Authorization: Bearer $JWT"
  fi
  [ "$(sql "select count(*) from auth.sessions where user_id = '$1'" 2>/dev/null)" = "0" ]
}
cleanup() {
  local id
  for id in ${OWNER:-} ${PAYER:-}; do
    retire "$id" || echo "warning: the test account $id could not be closed; close it by hand"
  done
  # No secret stays on the disposable backend. The business and its two people do: an issued invoice is never deleted.
  if [ -n "${WS:-}" ]; then
    sql "delete from public.payment_credentials where workspace_id = '$WS'" >/dev/null 2>&1 \
      || echo "warning: the test credentials of workspace $WS could not be removed; remove them by hand"
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
fail() { record fail fail "$*"; echo "fail: $*"; exit 1; }

# A payment whose notification is lost is found by the scheduled recovery, so a backend without it is not ready to be judged.
recovered=$(sql "select coalesce((select last_run_started_at > now() - interval '1 day' from public.payment_reconciliation_schedule), false)") \
  || not_run "SANDBOX_DB_URL (the database did not answer)"
[ "$recovered" = "t" ] \
  || not_run "PAYMENT_RECONCILE_SECRET and its Vault secret (the scheduled recovery of open payments has not answered in the last day)"

EMAIL="sandbox-payer-$RUN@deskilo.test"
# It lives in this process only: never printed, never in the record.
PASSWORD=$(a_password)
# account <e-mail>: the id of a new confirmed account of the run.
account() {
  printf '{"email":"%s","password":"%s","email_confirm":true}' "$1" "$PASSWORD" \
    | curl -s -X POST "$SANDBOX_URL/auth/v1/admin/users" \
    -H "apikey: $SANDBOX_SERVICE_ROLE_KEY" -H "Authorization: Bearer $SANDBOX_SERVICE_ROLE_KEY" \
    -H 'Content-Type: application/json' --data-binary @- | json "['id']"
}
OWNER=$(account "sandbox-owner-$RUN@deskilo.test") || fail "could not create the owner on the disposable backend"
PAYER=$(account "$EMAIL") || fail "could not create the payer on the disposable backend"
JWT=$(printf '{"email":"%s","password":"%s"}' "$EMAIL" "$PASSWORD" \
  | curl -s -X POST "$SANDBOX_URL/auth/v1/token?grant_type=password" \
  -H "apikey: $SANDBOX_ANON_KEY" -H 'Content-Type: application/json' --data-binary @- | json "['access_token']") \
  || fail "the payer could not sign in"
WS=$(as_user "$OWNER" "select public.create_workspace('Sandbox $RUN', 'FR', 'EUR', 'Europe/Paris', 'prod', false,
       '{\"onlinePayments\": true, \"invoicing\": true, \"standaloneInvoicing\": true}'::jsonb)")
[ -n "$WS" ] || fail "could not create the fixture workspace"
# What an invoice needs: who issues it, a rate, and who it is for.
MEMBER=$(sql "update public.workspaces set vat_regime = 'vat_registered', vat_regime_confirmed_at = now(), vat_id = 'FR40303265045',
                legal_id = '30326504500014', street = '1 rue du Test', city = 'Paris', postal_code = '75001',
                address = '1 rue du Test, 75001 Paris' where id = '$WS';
              insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
                values ('$WS', 'Standard', 20, 'S', true, 'standard');
              update public.profiles set display_name = 'Sandbox Customer', street = '2 rue du Test', postal_code = '75002',
                city = 'Paris', country_code = 'FR' where id = '$PAYER';
              insert into public.members (workspace_id, user_id, status) values ('$WS', '$PAYER', 'active') returning id" \
  | grep -E '^[0-9a-f-]{36}$') || fail "could not make the customer"
DRAFT=$(as_user "$OWNER" "select public.save_standalone_invoice_draft_v1('$WS', null, null, '$MEMBER', public.workspace_today('$WS'),
          public.workspace_today('$WS') + 30, '', '', jsonb_build_array(jsonb_build_object('description', 'Sandbox service',
            'quantity', '1', 'unit_price', ($INVOICE_CENTS / 100.0)::numeric(12,2)::text, 'basis', 'gross', 'supply', 'general',
            'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62')))) ->> 'draft_id'")
[ -n "$DRAFT" ] || fail "the server did not take the draft of the invoice"
INVOICE=$(as_user "$OWNER" "select public.issue_standalone_invoice_v1('$WS', '$DRAFT', 1, gen_random_uuid()) ->> 'invoice_id'")
[ -n "$INVOICE" ] || fail "the server did not issue the invoice"
due() { sql "select public.invoice_still_due_cents('$INVOICE')"; }
[ "$(due)" = "$INVOICE_CENTS" ] || fail "the issued invoice is due $(due) instead of $INVOICE_CENTS minor units"
BY_HAND=$((INVOICE_CENTS - AMOUNT))
if [ "$BY_HAND" -gt 0 ]; then
  received=$(sql "insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period,
                    occurred_on, allocation_mode)
                  select '$WS', '$MEMBER', 'credit', 'payment', $BY_HAND, 'received by hand', to_char(d, 'YYYY-MM'), d, 'explicit'
                    from public.workspace_today('$WS') d returning id" | grep -E '^[0-9a-f-]{36}$') \
    || fail "could not record the part received by hand"
  as_user "$OWNER" "select public.match_invoice('$INVOICE', '$received', 'under_accepted', 'the rest is paid online')" >/dev/null \
    || fail "the part received by hand was not applied to the invoice"
fi
DUE_BEFORE=$(due)
[ "$DUE_BEFORE" = "$AMOUNT" ] || fail "the invoice is due $DUE_BEFORE instead of the $AMOUNT the provider is to be paid"
case "$PROVIDER" in
  stripe) CONFIG="json_build_object('secret_key', '$STRIPE_TEST_SECRET_KEY', 'webhook_secret', '$STRIPE_TEST_WEBHOOK_SECRET', 'return_url', 'https://example.test/return')" ;;
  paypal) CONFIG="json_build_object('client_id', '$PAYPAL_SANDBOX_CLIENT_ID', 'secret', '$PAYPAL_SANDBOX_SECRET', 'env', 'sandbox', 'webhook_id', '$PAYPAL_SANDBOX_WEBHOOK_ID', 'return_url', 'https://example.test/return')" ;;
  mollie|wero) CONFIG="json_build_object('api_key', '$MOLLIE_TEST_API_KEY', 'return_url', 'https://example.test/return')" ;;
esac
sql "insert into public.payment_credentials (workspace_id, provider, config) values ('$WS', '$PROVIDER', $CONFIG::jsonb)" >/dev/null \
  || fail "could not configure the test credentials"

REQUEST=$(python3 -c 'import uuid; print(uuid.uuid4())')
# order: the payer asks for the payment of the invoice, always under the run's one request id.
order() {
  curl -s -o "$WORK/out" -w '%{http_code}' -X POST "$SANDBOX_URL/functions/v1/create-payment-order" \
    -H "Authorization: Bearer $JWT" -H "apikey: $SANDBOX_ANON_KEY" -H 'Content-Type: application/json' \
    -d "{\"workspace_id\":\"$WS\",\"provider\":\"$PROVIDER\",\"member_id\":\"$MEMBER\",\"amount_cents\":$AMOUNT,\"currency\":\"EUR\",\"standalone\":true,\"request_id\":\"$REQUEST\",\"invoice_ids\":[\"$INVOICE\"]}"
}
code=$(order)
if [ "$code" = "409" ] && grep -q '"test_keys"' "$WORK/out"; then
  not_run "DESKILO_ALLOW_TEST_PAYMENTS=true in the functions' environment (test payments are switched off)"
fi
[ "$code" = "200" ] || fail "the deployed order handler answered $code: $(cat "$WORK/out")"
SESSION=$(json "['order_id']" < "$WORK/out")
URL=$(json "['approve_url']" < "$WORK/out")
code=$(order)
[ "$code" = "200" ] || fail "the same request sent again answered $code: $(cat "$WORK/out")"
again=$(json "['order_id']" < "$WORK/out")
[ "$again" = "$SESSION" ] || fail "the same request sent again opened another order: $again beside $SESSION"
opened=$(sql "select count(*) from public.payment_intents where workspace_id = '$WS'")
[ "$opened" = "1" ] || fail "one request left $opened payments instead of one"
if [ "$PROVIDER" = "stripe" ]; then
  API_VERSION=$(curl -s -D - -o /dev/null "$STRIPE_API/v1/checkout/sessions/$SESSION" \
    -u "$STRIPE_TEST_SECRET_KEY:" | sed -n 's/^[Ss]tripe-[Vv]ersion: *//p' | tr -d '\r')
fi
echo "$PROVIDER order $SESSION opened in test mode (${API_VERSION:-unknown API version}); the same request answered the same order"
echo
echo "ACTION REQUIRED — pay it by hand, in a browser, in TEST mode:"
echo "  1. open $URL"
case "$PROVIDER" in
  stripe) echo "  2. card 4242 4242 4242 4242, any future expiry, any CVC, any postcode" ;;
  paypal) echo "  2. log in with a PayPal SANDBOX buyer account and approve; the deployed webhook captures" ;;
  mollie) echo "  2. pick any method on Mollie's test page and choose 'Paid'" ;;
  wero) echo "  2. on Mollie's Wero test page choose 'Paid'" ;;
esac
echo "  3. this runner waits up to ${PAYMENT_SANDBOX_WAIT:-600}s for the deployed webhook to settle it"
echo

status=""
for _ in $(seq 1 $(( ${PAYMENT_SANDBOX_WAIT:-600} / 5 ))); do
  status=$(sql "select status from public.payment_intents where provider = '$PROVIDER' and order_id = '$SESSION'")
  [ "$status" = "created" ] || break
  sleep 5
done
case "$status" in
  captured) ;;
  failed) fail "$PROVIDER reported the payment as failed, canceled or expired; the intent is marked failed and nothing was credited." ;;
  *) fail "the webhook never reached the backend within ${PAYMENT_SANDBOX_WAIT:-600}s: the intent is still pending, which is what the member would see." ;;
esac
credits=$(sql "select count(*) from public.ledger_entries l join public.payment_intents i on i.ledger_entry_id = l.id
                where i.order_id = '$SESSION' and l.amount_cents = i.amount_cents and l.period = i.period and l.member_id = i.member_id")
[ "$credits" = "1" ] || fail "captured, but the capture names $credits matching posting(s) instead of one"
APPLIED=$(sql "select coalesce(sum(p.amount_cents), 0) from public.invoice_match_payments p
                 join public.payment_intents i on i.ledger_entry_id = p.payment_ledger_id
                where p.invoice_id = '$INVOICE' and i.order_id = '$SESSION'")
DUE_AFTER=$(due)
[ "$APPLIED" = "$AMOUNT" ] || fail "captured $AMOUNT, but $APPLIED was applied to the invoice"
[ "$DUE_AFTER" = "0" ] || fail "the invoice is still due $DUE_AFTER after its last part was paid"
echo "invoice: $INVOICE_CENTS issued, $APPLIED applied by this payment, $DUE_AFTER still due"

# resend: asks the provider for its last notification of this order once more; answers 1 where it offers no such thing.
resend() {
  local event endpoint token
  case "$PROVIDER" in
    stripe)
      event=$(curl -s -G "$STRIPE_API/v1/events" -u "$STRIPE_TEST_SECRET_KEY:" -d limit=100 \
        -d 'types[]=checkout.session.completed' -d 'types[]=checkout.session.async_payment_succeeded' \
        | python3 -c 'import json,sys; print(next(e["id"] for e in json.load(sys.stdin)["data"] if e["data"]["object"]["id"] == sys.argv[1]))' "$SESSION" 2>/dev/null) || return 1
      endpoint=$(curl -s -G "$STRIPE_API/v1/webhook_endpoints" -u "$STRIPE_TEST_SECRET_KEY:" -d limit=100 \
        | python3 -c 'import json,sys; print(next(e["id"] for e in json.load(sys.stdin)["data"] if e["url"] == sys.argv[1]))' "${SANDBOX_URL%/}/functions/v1/stripe-webhook" 2>/dev/null) || return 1
      curl -sf -o /dev/null -X POST "$STRIPE_API/v1/events/$event/retry" -u "$STRIPE_TEST_SECRET_KEY:" -d "webhook_endpoint=$endpoint" ;;
    paypal)
      token=$(curl -s -X POST "$PAYPAL_SANDBOX_ORIGIN/v1/oauth2/token" -u "$PAYPAL_SANDBOX_CLIENT_ID:$PAYPAL_SANDBOX_SECRET" \
        -d grant_type=client_credentials | json "['access_token']" 2>/dev/null) || return 1
      event=$(curl -s -G "$PAYPAL_SANDBOX_ORIGIN/v1/notifications/webhooks-events" -H "Authorization: Bearer $token" -d page_size=100 \
        | python3 -c '
import json, sys
for e in json.load(sys.stdin)["events"]:
    r = e["resource"]
    if sys.argv[1] in (r.get("id"), r.get("supplementary_data", {}).get("related_ids", {}).get("order_id")):
        print(e["id"]); break
else: sys.exit(1)' "$SESSION" 2>/dev/null) || return 1
      curl -sf -o /dev/null -X POST "$PAYPAL_SANDBOX_ORIGIN/v1/notifications/webhooks-events/$event/resend" \
        -H "Authorization: Bearer $token" -H 'Content-Type: application/json' -d "{\"webhook_ids\":[\"$PAYPAL_SANDBOX_WEBHOOK_ID\"]}" ;;
    *) return 1 ;;
  esac
}
if resend; then
  # The provider delivers on its own time and the backend keeps no trace of a repeat: the wait is the evidence there is.
  sleep "${PAYMENT_RESEND_WAIT:-30}"
  REPEATED="its last notification, sent again by the provider, changed nothing"
else
  REPEATED="the provider offered no repeat of its last notification"
fi
credits=$(sql "select count(*) from public.ledger_entries l
                where l.workspace_id = '$WS' and l.kind = 'credit' and l.category = 'payment' and l.description <> 'received by hand'")
[ "$credits" = "1" ] || fail "the invoice's payment is credited $credits times instead of once"
[ "$(due)" = "$DUE_AFTER" ] || fail "the invoice is due $(due) after the repeated notification, $DUE_AFTER before it"
echo "one credit; $REPEATED"
findings=$(as_user "$OWNER" "select count(*) from public.reconcile_workspace('$WS')")
[ -n "$findings" ] || fail "reconcile_workspace did not answer"
[ "$findings" = "0" ] || fail "reconcile_workspace reports $findings finding(s)"
record pass pass "One invoice of $INVOICE_CENTS minor units issued by the server, one $PROVIDER order of $AMOUNT for it opened by the deployed create-payment-order (the same request again answered the same order), paid in the provider's test mode, settled once by the deployed webhook: captured, $APPLIED applied to the invoice, $DUE_AFTER still due, one credit; $REPEATED; reconciliation clean. No real charge: test mode only."
echo "pass"
}

# Everything the runner prints goes through the redaction; the exit code
# is main's own, not the filter's.
main "$@" 2>&1 | redact
exit "${PIPESTATUS[0]}"
