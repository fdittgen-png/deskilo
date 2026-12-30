-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, payment_adjustments; one function for the payment functions, payment_adjustment_put_v1; helpers; the claim of the recovery
--  takes a parameter more, whose default is what it did before)
-- An app of the last release reads a payment as before: reversed while a provider holds or took money of it, captured otherwise. New for it is
-- only that a payment whose dispute was won is captured again.
--
-- Each refund and each dispute a payment provider reports is a record of its payment, known by the provider's own number.
--   * The same number again changes the state of its record. It never adds one, so 20 and 30 are two records however often they are reported.
--   * A record may come before its payment is recorded. The payment is then settled as always, once, and is reversed at that moment.
--   * A record is an observation. Nothing is booked here and nothing changes what a customer owes.

-- ── 1. the records ───────────────────────────────────────────────────────
alter table public.payment_intents add constraint payment_intents_of_workspace unique (workspace_id, id);

create table public.payment_adjustments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  intent_id uuid not null,
  provider text not null,
  -- the provider's own number of the refund, the dispute or the fee; null: reported without one
  provider_number text check (btrim(provider_number) <> ''),
  kind text not null check (kind in ('refund', 'dispute', 'fee')),
  -- in minor units of [currency]; null: the amount was not reported
  amount_cents bigint check (amount_cents >= 0),
  -- the provider's: it may differ from the payment's, and is then never added to it
  currency text check (currency ~ '^[A-Z]{3}$'),
  state text not null,
  -- the provider's day; null: not reported
  occurred_at timestamptz,
  first_reported_at timestamptz not null default now(),
  last_reported_at timestamptz not null default now(),
  -- one word of the provider, never a sentence: a sentence could name a person
  reason text check (reason ~ '^[A-Za-z0-9_.]{1,60}$'),
  -- a number is the provider's within the account of one business: another business may have the same one
  constraint payment_adjustments_number_once unique (workspace_id, provider, kind, provider_number),
  foreign key (workspace_id, intent_id) references public.payment_intents(workspace_id, id) on delete cascade,
  constraint payment_adjustments_amount_whole check ((amount_cents is null) = (currency is null)),
  -- ended: the dispute is over and the provider did not say for whom
  constraint payment_adjustments_state_of_kind check (case kind
    when 'refund' then state in ('open', 'done', 'failed')
    when 'dispute' then state in ('open', 'won', 'lost', 'ended')
    else state in ('done', 'failed') end)
);
create unique index payment_adjustments_unnumbered_once on public.payment_adjustments (intent_id, kind) where provider_number is null;
create index payment_adjustments_intent on public.payment_adjustments (workspace_id, intent_id);
create index payment_adjustments_open on public.payment_adjustments (workspace_id, first_reported_at) where state = 'open';

comment on table public.payment_adjustments is
  'Each refund, dispute and dispute fee a payment provider reported for an online payment, by the provider''s own number. Written by the service role only.';

-- What was reversed until now is one record each: neither its number nor its amount was kept apart, so neither is guessed. Written before the
-- table has its guards, so that a business at rest keeps its records too.
insert into public.payment_adjustments (workspace_id, intent_id, provider, kind, state, first_reported_at, last_reported_at, reason)
select i.workspace_id, i.id, i.provider, k.kind, case k.kind when 'dispute' then 'open' else 'done' end,
       coalesce(i.reversed_at, i.created_at), coalesce(i.reversed_at, i.created_at), substring(i.reversal_reason from '^[A-Za-z0-9_.]{1,60}')
  from public.payment_intents i
  cross join lateral (select case when i.reversal_reason ~* '(dispute|chargeback)' then 'dispute' else 'refund' end as kind) k
 where i.status = 'reversed';

select public.ensure_system_columns('payment_adjustments');
select public.ensure_table_guards('public.payment_adjustments', array['viewFinances', 'issueInvoices'], null);
-- Read like the payment itself: the person whose payment it is reads its records too.
create policy payment_adjustments_own on public.payment_adjustments for select to authenticated
  using (exists (select 1 from public.payment_intents i join public.members m on m.id = i.member_id
                  where i.id = payment_adjustments.intent_id and m.user_id = (select auth.uid())));

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('payment_adjustments', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 2. what the records say of their payment ─────────────────────────────
-- Whether a refund or a dispute in [p_state] took or holds money of its payment. Only a refund that failed and a dispute that was won do not.
create function public.payment_adjustment_holds(p_state text)
returns boolean
language sql
immutable
set search_path to 'public'
as $fn$ select p_state in ('open', 'done', 'lost', 'ended') $fn$;
revoke execute on function public.payment_adjustment_holds(text) from public, anon, authenticated;
comment on function public.payment_adjustment_holds(text) is 'Whether a refund or a dispute in this state took or holds money of its payment.';

-- Sets the payment [p_intent_id] to what its records say and answers its status: reversed while at least one of them took or holds money,
-- captured when none does. A payment that is not captured yet stays as it is, and one that stays reversed keeps its reason and what a person
-- marked. A payment that turns reversed takes the reason and the day from the record that causes it ([p_told] is the reason where given), and
-- waits for a person: whoever looked before looked at another reversal. A fee holds nothing. The caller holds the payment's lock.
create function public.payment_follows_adjustments(p_intent_id uuid, p_told text default null)
returns text
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_status text;
  v_cause public.payment_adjustments;
begin
  select status into v_status from public.payment_intents where id = p_intent_id;
  -- Nothing holds money of a captured payment, so the one that does now is the cause; of several kept before the payment, the first.
  select * into v_cause from public.payment_adjustments
   where intent_id = p_intent_id and kind <> 'fee' and public.payment_adjustment_holds(state)
   order by first_reported_at, id limit 1;
  if v_status = 'captured' and v_cause.id is not null then
    update public.payment_intents
       set status = 'reversed', reversed_at = v_cause.last_reported_at, reversal_reviewed_at = null,
           -- its last two words are the amount and the currency: released apps read them there
           reversal_reason = coalesce(nullif(left(p_told, 200), ''),
             concat_ws(' ', case v_cause.kind when 'dispute' then 'chargeback' else 'refund' end,
                       round(v_cause.amount_cents / power(10::numeric, public.currency_minor_digits(v_cause.currency)),
                             public.currency_minor_digits(v_cause.currency))::text, v_cause.currency))
     where id = p_intent_id
    returning status into v_status;
  elsif v_status = 'reversed' and v_cause.id is null then
    update public.payment_intents set status = 'captured' where id = p_intent_id returning status into v_status;
  end if;
  return v_status;
end;
$fn$;
revoke execute on function public.payment_follows_adjustments(uuid, text) from public, anon, authenticated;
comment on function public.payment_follows_adjustments(uuid, text) is
  'Sets a payment to reversed or captured as its refunds and disputes say, and answers its status.';

-- ── 3. the one writer ────────────────────────────────────────────────────
-- Keeps one refund, dispute or dispute fee as the provider told it, on the payment [p_intent_id], and answers the payment's status.
-- The provider's number [p_number] is known: its record takes the new state. Otherwise a record is added.
-- A record of the same kind that was reported without a number says that money is held. A numbered one that holds money is that report, told
-- better, and takes it over. One that holds none (a refund that failed, a dispute that was won) stands beside it and lets nothing go, unless
-- [p_whole_list_no_other_holds] is true: the complete list of this payment was read, and nothing in it of this kind holds money, or the one put
-- now is the only one that does.
create function public.payment_adjustment_put_v1(p_intent_id uuid, p_kind text, p_number text, p_state text,
  p_amount_cents bigint default null, p_currency text default null, p_occurred_at timestamptz default null, p_reason text default null,
  p_whole_list_no_other_holds boolean default false)
returns text
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_intent public.payment_intents;
  v_old public.payment_adjustments;
  v_unnumbered uuid;
  v_state text := p_state;
  v_currency text := case when p_amount_cents is not null then upper(p_currency) end;
  v_reason text := case when p_reason ~ '^[A-Za-z0-9_.]{1,60}$' then p_reason end;
begin
  if coalesce(btrim(p_number), '') = '' then
    raise exception 'a report of a refund, a dispute or a fee needs the provider''s number' using errcode = 'DK409';
  end if;
  select * into v_intent from public.payment_intents where id = p_intent_id for update;
  if v_intent.id is null then
    raise exception 'unknown payment' using errcode = 'DK409';
  end if;
  -- the fee of the payment itself stands on the payment (record_provider_fee_v1)
  if p_kind = 'fee' and p_number = v_intent.provider_transaction_id then
    return v_intent.status;
  end if;
  select * into v_old from public.payment_adjustments
   where workspace_id = v_intent.workspace_id and provider = v_intent.provider and kind = p_kind and provider_number = p_number;
  if v_old.intent_id <> v_intent.id then
    raise exception 'this number belongs to another payment' using errcode = 'DK409';
  end if;
  -- Reports come in any order and carry no time of their own. "open" is always the older word: it never replaces a final state. Between two
  -- final states the one just read from the provider holds.
  if p_state = 'open' and v_old.id is not null then
    v_state := v_old.state;
  end if;
  -- a complete list in which nothing else holds money leaves nothing the report without a number could stand for
  if public.payment_adjustment_holds(v_state) or p_whole_list_no_other_holds then
    select id into v_unnumbered from public.payment_adjustments
     where intent_id = v_intent.id and kind = p_kind and provider_number is null;
    if v_old.id is null then
      v_old.id := v_unnumbered;
    else
      -- the number has its record already: the report without one is that record and goes
      delete from public.payment_adjustments where id = v_unnumbered;
    end if;
  end if;
  if v_old.id is null then
    insert into public.payment_adjustments
      (workspace_id, intent_id, provider, provider_number, kind, amount_cents, currency, state, occurred_at, reason)
    values (v_intent.workspace_id, v_intent.id, v_intent.provider, p_number, p_kind, p_amount_cents, v_currency, v_state, p_occurred_at, v_reason);
  else
    update public.payment_adjustments
       set provider_number = p_number,
           state = v_state,
           amount_cents = coalesce(p_amount_cents, amount_cents),
           currency = coalesce(v_currency, currency),
           occurred_at = coalesce(p_occurred_at, occurred_at),
           reason = coalesce(v_reason, reason),
           last_reported_at = now()
     where id = v_old.id;
  end if;
  return public.payment_follows_adjustments(v_intent.id);
end;
$fn$;
revoke execute on function public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean) from public, anon, authenticated;
grant execute on function public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean) to service_role;
comment on function public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean) is
  'Keeps one refund, dispute or dispute fee a payment provider reported, by the provider''s own number. Service role only.';

-- restates 0757
-- A report without the provider's number: a payment and a reason. It is kept as one record, its amount not reported, unless a record of its
-- kind already holds money of the payment. A refund that failed or a dispute that was won holds none, so the report is kept beside it.
create or replace function public.mark_payment_reversed(p_provider text, p_order_id text, p_reason text)
returns text
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_intent public.payment_intents;
  v_kind text := case when p_reason ~* '(dispute|chargeback)' then 'dispute' else 'refund' end;
begin
  select * into v_intent from public.payment_intents where provider = p_provider and order_id = p_order_id for update;
  if v_intent.id is null then return null; end if;
  if not exists (select 1 from public.payment_adjustments a where a.intent_id = v_intent.id and a.kind = v_kind
                    and public.payment_adjustment_holds(a.state)) then
    insert into public.payment_adjustments (workspace_id, intent_id, provider, kind, state, reason)
    values (v_intent.workspace_id, v_intent.id, v_intent.provider, v_kind, case v_kind when 'dispute' then 'open' else 'done' end,
            substring(p_reason from '^[A-Za-z0-9_.]{1,60}'));
  end if;
  return public.payment_follows_adjustments(v_intent.id, p_reason);
end;
$fn$;
revoke execute on function public.mark_payment_reversed(text, text, text) from public, anon, authenticated;

-- ── 4. the payment that comes after its refund ───────────────────────────
-- Settled whole and once, as always, and only then set to what its records say: both are visible.
do $patch$
declare
  v text := pg_get_functiondef('public.settle_online_payment(text, text, text, integer)'::regprocedure);
  v_old text := $a$     where public.payment_intents.id = v_intent.id;
  end if;
end;$a$;
begin
  if (length(v) - length(replace(v, v_old, ''))) <> length(v_old) then
    raise exception 'settle_online_payment: its end is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_old, $a$     where public.payment_intents.id = v_intent.id;
  end if;
  perform public.payment_follows_adjustments(v_intent.id);
end;$a$);
end
$patch$;

-- A payment that stands again after a dispute was not paid a second time: what waits for money that comes late is told of the capture only.
create or replace trigger session_deposits_on_capture after update of status on public.payment_intents
  for each row when (new.status = 'captured' and old.status is distinct from 'captured' and old.status is distinct from 'reversed'
                     and new.claim_withdrawn_at is not null and new.claimed_invoice_ids is not null)
  execute function public.session_deposits_on_capture();
create or replace trigger session_place_purchases_on_capture after update of status on public.payment_intents
  for each row when (new.status = 'captured' and old.status is distinct from 'captured' and old.status is distinct from 'reversed'
                     and new.claim_withdrawn_at is not null and new.claimed_invoice_ids is not null)
  execute function public.session_place_purchases_on_capture();

-- ── 5. the recovery asks again ───────────────────────────────────────────
-- How long after its first report an open refund or dispute is asked for again. A dispute takes months; after that a person looks.
create function public.payment_adjustment_asked_for()
returns interval
language sql
immutable
set search_path to 'public'
as $fn$ select make_interval(days => 180) $fn$;
revoke execute on function public.payment_adjustment_asked_for() from public, anon, authenticated;
comment on function public.payment_adjustment_asked_for() is 'How long the recovery asks a provider again for a refund or a dispute that is open.';

-- Both get a parameter and are therefore made anew: beside the old statement a call without it would fit two functions.
drop function if exists public.payment_reconciliation_claim_v1(integer, timestamptz, integer);
drop function if exists public.payment_reconciliation_due(uuid);

-- restates 0798
-- What the recovery asks the provider about: the attempts left open, as before, and with [p_with_adjustments] also the payments with a refund or
-- a dispute that is open. Both wait the same time between two questions.
create or replace function public.payment_reconciliation_due(p_workspace_id uuid, p_with_adjustments boolean default false)
returns table(intent_id uuid, last_checked_at timestamptz, created_at timestamptz)
language sql
stable security definer
set search_path to ''
as $fn$
  select i.id, c.last_checked_at, i.created_at
    from (select o.id from public.payment_intents o
           where o.workspace_id = p_workspace_id and o.status = 'created'
             and case when o.order_id like 'pending:%'
                      then o.created_at < now() - public.payment_resend_window()
                      else o.created_at < now() - public.payment_read_after(o.provider) end
          union
          select a.intent_id from public.payment_adjustments a
            join public.payment_intents p on p.id = a.intent_id and p.status in ('captured', 'reversed')
           where p_with_adjustments and a.workspace_id = p_workspace_id and a.state = 'open'
             and a.first_reported_at > now() - public.payment_adjustment_asked_for()) t
    join public.payment_intents i on i.id = t.id
    left join public.payment_reconciliation_checks c on c.intent_id = i.id
   where public.payment_open_lifetime(i.provider) is not null
     and (c.last_checked_at is null
          or c.last_checked_at < now() - case
               when i.created_at > now() - public.payment_open_lifetime(i.provider)
               then public.payment_reconcile_backoff(0)
               else public.payment_reconcile_backoff(c.checks) end);
$fn$;
revoke execute on function public.payment_reconciliation_due(uuid, boolean) from public, anon, authenticated;

-- Its text is the one 1498 left behind. Hands one business to a run of the recovery. With [p_with_adjustments] it also takes a business that has only an open refund or dispute, and
-- says of each payment what is asked. A recovery delivered before does not know that question and would take such a payment for an attempt that
-- is still open: without the parameter it is handed what it always was, and nothing is noted of the rest.
-- restates 0798
create or replace function public.payment_reconciliation_claim_v1(p_lease_seconds integer, p_run_started timestamp with time zone, p_limit integer,
  p_with_adjustments boolean default false)
 RETURNS TABLE(workspace_id uuid, lease_token uuid, intents jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_ws uuid;
  v_token uuid := gen_random_uuid();
  v_ids uuid[];
begin
  if p_lease_seconds is null or p_lease_seconds < 1 or p_run_started is null
     or p_limit is null or p_limit < 1 then
    raise exception 'a lease, the run''s start and a limit are required' using errcode = 'DK409';
  end if;
  insert into public.payment_reconciliation_state (workspace_id)
  select distinct i.workspace_id from public.payment_intents i
   where i.status = 'created' and not public.business_at_rest(i.workspace_id)
  union
  select a.workspace_id from public.payment_adjustments a
   where p_with_adjustments and a.state = 'open' and not public.business_at_rest(a.workspace_id)
  on conflict do nothing;
  select s.workspace_id into v_ws
    from public.payment_reconciliation_state s
   where (s.lease_until is null or s.lease_until < now())
     and (s.last_attempt_at is null or s.last_attempt_at < p_run_started) and not public.business_at_rest(s.workspace_id)
     and exists (select 1 from public.payment_reconciliation_due(s.workspace_id, p_with_adjustments))
   order by s.last_attempt_at nulls first, s.workspace_id
   limit 1
   for update of s skip locked;
  if v_ws is null then
    return;
  end if;
  select array_agg(d.intent_id order by d.last_checked_at nulls first, d.created_at, d.intent_id)
    into v_ids
    from (select * from public.payment_reconciliation_due(v_ws, p_with_adjustments)
           order by last_checked_at nulls first, created_at, intent_id
           limit p_limit) d;
  update public.payment_reconciliation_state
     set last_unfinished_at = case when lease_token is not null then now() else last_unfinished_at end,
         last_error = case when lease_token is not null then 'unfinished' else last_error end,
         lease_token = v_token,
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_attempt_at = now(),
         claimed = v_ids
   where workspace_id = v_ws;
  return query
  select v_ws, v_token, coalesce(jsonb_agg(jsonb_build_object(
           'id', i.id, 'provider', i.provider, 'order_id', i.order_id,
           'amount_cents', i.amount_cents, 'currency', i.currency, 'reference', i.reference,
           -- a PayPal order that answers not-found may be ended now ...
           'gone_may_end', i.provider = 'paypal' and i.created_at < now() - public.payment_paypal_gone_after(),
           -- ... if this job saw it created or approved under these credentials
           'seen_state', c.seen_state, 'seen_client', c.seen_client,
           -- an approval is captured by the job only inside the lifetime
           'may_capture', i.created_at > now() - public.payment_open_lifetime(i.provider))
           -- what is asked: the payment itself, or its refunds and disputes by the number the provider gave the payment
           || case when p_with_adjustments then jsonb_build_object('capture_id', i.capture_id,
                'ask', case when i.status = 'created' then 'payment' else 'adjustments' end) else '{}'::jsonb end
           order by array_position(v_ids, i.id)), '[]'::jsonb)
    from public.payment_intents i
    left join public.payment_reconciliation_checks c on c.intent_id = i.id
   where i.id = any (v_ids);
end;
$function$;
revoke execute on function public.payment_reconciliation_claim_v1(integer, timestamptz, integer, boolean) from public, anon, authenticated;
grant execute on function public.payment_reconciliation_claim_v1(integer, timestamptz, integer, boolean) to service_role;

-- The end of a run keeps the time of the last question while a refund or a dispute of the payment is open.
do $patch$
declare
  v text := pg_get_functiondef('public.payment_reconciliation_finish_v1(uuid, uuid, jsonb)'::regprocedure);
  v_was text := $a$c.workspace_id = p_workspace_id and i.status <> 'created';$a$;
begin
  if (length(v) - length(replace(v, v_was, ''))) <> length(v_was) then
    raise exception 'payment_reconciliation_finish_v1: an anchor is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_was, $a$c.workspace_id = p_workspace_id and i.status <> 'created'
     and not exists (select 1 from public.payment_adjustments a where a.intent_id = i.id and a.state = 'open');$a$);
end
$patch$;

select public.set_deskilo_schema_version(1525);
