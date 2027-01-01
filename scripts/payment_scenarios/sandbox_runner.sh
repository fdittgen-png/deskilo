# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The rehearsal of scripts/payment_sandbox_check.sh on the local stack, with a
# stand-in for Stripe (sandbox_gateway.py) that pays and notifies by itself.
# Sourced by edge_payment_check.sh --settle sandbox_runner, so it inherits the
# stack's addresses, the order handler and the ports. It proves the runner an
# operator later points at a disposable backend: a missing setting is
# `not_run` and names it, a whole invoice is paid, a part of one is paid.
GATEWAY_PORT=18995
WEBHOOK_PORT=18994
LOCAL_SECRET="whsec_local_$RUN"

# rehearse <expected exit> <text the output must hold> [runner arguments]
rehearse() {
  local want="$1" text="$2" got; shift 2
  STRIPE_TEST_SECRET_KEY="sk_test_stub" STRIPE_TEST_WEBHOOK_SECRET="$LOCAL_SECRET" \
  SANDBOX_URL="http://127.0.0.1:$GATEWAY_PORT" STRIPE_API_BASE="http://127.0.0.1:$STUB_PORT" \
  SANDBOX_ANON_KEY="$ANON_KEY" SANDBOX_SERVICE_ROLE_KEY="$SERVICE_KEY" SANDBOX_DB_URL="$DB_URL" \
  PAYMENT_SANDBOX_WAIT=60 PAYMENT_RESEND_WAIT=3 \
    bash scripts/payment_sandbox_check.sh --provider stripe --backend local "$@" > "$WORK/rehearsal" 2>&1
  got=$?
  cat "$WORK/rehearsal"
  [ "$got" = "$want" ] || { cat "$WORK/gateway.log" "$WORK/webhook.log"; fail "the runner answered $got instead of $want"; }
  grep -qF -- "$text" "$WORK/rehearsal" || fail "the runner did not say '$text'"
}

# accounts_closed: no account a run left behind has a session, nor a password that follows from the run's name.
accounts_closed() {
  local open
  open=$(sql "select (select count(*) from auth.sessions s join auth.users u on u.id = s.user_id where u.email like 'sandbox-%@deskilo.test')
                   + (select count(*) from auth.users u where u.email like 'sandbox-%@deskilo.test' and u.encrypted_password
                        = extensions.crypt('Sandbox-' || substring(u.email from '[0-9]+') || '!', u.encrypted_password))")
  [ "$open" = "0" ] || fail "the runs left $open open account(s) or session(s)"
  if grep -q '^warning:' "$WORK/rehearsal"; then fail "the runner could not clean up"; fi
}

# The stand-in takes the place of the plain stub, whose sessions nobody pays.
kill "$STUB_PID" 2>/dev/null; wait "$STUB_PID" 2>/dev/null
for port in "$STUB_PORT" "$GATEWAY_PORT" "$WEBHOOK_PORT"; do
  for _ in $(seq 1 30); do port_free "$port" && break; sleep 1; done
done
python3 scripts/payment_scenarios/sandbox_gateway.py "$GATEWAY_PORT" "$STUB_PORT" "$API_URL" "$FN" \
  "http://127.0.0.1:$WEBHOOK_PORT" "$LOCAL_SECRET" "cs_test_${RUN}_local" > "$WORK/gateway.log" 2>&1 &
STUB_PID=$!
SUPABASE_URL="$API_URL" SUPABASE_SERVICE_ROLE_KEY="$SERVICE_KEY" DESKILO_ALLOW_TEST_PAYMENTS=true \
DENO_SERVE_ADDRESS="tcp:127.0.0.1:$WEBHOOK_PORT" \
  deno run --lock=supabase/functions/deno.lock --frozen \
    --allow-net --allow-env --allow-read --allow-import \
  supabase/functions/stripe-webhook/index.ts > "$WORK/webhook.log" 2>&1 &
WEBHOOK_PID=$!
trap 'kill $STUB_PID $FN_PID $WEBHOOK_PID 2>/dev/null; rm -rf "$WORK"' EXIT
for _ in $(seq 1 90); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$WEBHOOK_PORT" || true)
  [ "$code" = "405" ] && break
  sleep 1
done
[ "$code" = "405" ] || { cat "$WORK/webhook.log"; fail "the webhook handler did not start"; }

echo "--- the scheduled recovery has not answered"
sql "update public.payment_reconciliation_schedule set last_run_started_at = null" >/dev/null || fail "could not reset the recovery's marker"
rehearse 3 "not_run: missing PAYMENT_RECONCILE_SECRET"
sql "select public.payment_reconciliation_begin_v1()" >/dev/null || fail "could not mark a recovery run"

echo "--- test payments are switched off"
start_handler false
rehearse 3 "not_run: missing DESKILO_ALLOW_TEST_PAYMENTS=true"
accounts_closed
start_handler true

echo "--- a whole invoice"
rehearse 0 "1200 applied by this payment, 0 still due"
grep -q "changed nothing" build/payment_sandbox/payments.stripe-local-*.md || fail "the notification was not sent again"

echo "--- a part of an invoice"
rehearse 0 "700 applied by this payment, 0 still due" --amount 700
accounts_closed
echo "payment runner: not_run names the missing setting, a whole invoice and a part of one are paid and credited once"
