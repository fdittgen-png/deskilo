-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four tables; the German register_required rows of the readiness registry open for the fiskaly adapter; one trigger
-- on counter_receipts)
--
-- #4369 (CS7, slice 1 of 3) -- Germany: a till sale is signed by a cloud TSE before it is final. The owner chose fiskaly
-- SIGN DE (decision D3, recorded on #4369 with its BSI certificate). This file is the server's side; the edge function
-- that speaks to fiskaly (slice 2) and the app (slice 3) follow.
--   * The connection: a business's fiskaly TSS (its id, test or live) and its secrets (API key, API secret, the TSS's
--     admin PIN), kept in Vault as the e-invoice credentials are (0414): the table keeps only the word "vault" in their
--     place. Only the owner connects or disconnects; the owner and those who manage the sites read its status, never a
--     secret. Only the service role reads the secrets back, for the edge function.
--   * A client per till: the TSE client the till signs with (the edge function registers it at fiskaly first).
--   * A transaction per sale and draft revision: a durable state machine, requested -> unknown | signed | failed,
--     unknown -> signed | failed. Its id is made here once (fiskaly's `tx_id`): a request sent again, or a lost answer
--     read back, is the same transaction, never a second one. A signed or a failed transaction is never changed or
--     deleted. It keeps what was signed (the amounts per VAT rate and per payment type) and what the TSE answered
--     (number, start and end, signature value, counter and algorithm, public key, serials, the QR code's data).
--   * The outage record (AEAO zu § 146a Nr. 1.14.1): a failed transaction opens an outage of its till (start, reason),
--     the next signed one closes it.
--   * The gate: in Germany, where the business declares a cash-register obligation (`counter.fiscal_obligation` =
--     register_required), a sale becomes final only with a signed or a failed TSE transaction for its draft revision
--     whose payment amounts are its tenders'. A failed one is the outage procedure the decree allows (Nr. 1.14.2 and
--     1.14.3: the sale goes on, the receipt shows the failure); the frozen receipt carries the TSE block either way.
--     Without one the finalize is refused (DKL01, `tse_unsigned`). Corrections stay unavailable under register_required
--     in Germany until a correction is signed too.
--   * The registry (0893): under register_required, `issue_receipt`, `reconcile_tender` and `sign_fiscal` are supported
--     by the adapter `fiskaly_sign_de_v2`; `correct_receipt` and `export_fiscal` (DSFinV-K, CS8) stay unavailable.
-- Nothing changes outside Germany or under `none`.

-- ── 1. the connection ───────────────────────────────────────────────────────────────────────────────────────────
create table public.counter_tse_connections (
  workspace_id uuid primary key references public.workspaces (id) on delete cascade,
  provider text not null default 'fiskaly_sign_de_v2' check (provider in ('fiskaly_sign_de_v2')),
  tss_id uuid not null,
  environment text not null default 'test' check (environment in ('test', 'live')),
  config jsonb not null default '{}'::jsonb,
  connected_by_member_id uuid,
  foreign key (workspace_id, connected_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('counter_tse_connections');
select public.ensure_table_guards('public.counter_tse_connections', array['manageSites']);

create or replace function public.counter_tse_secret_keys()
returns text[] language sql immutable set search_path = public as $fn$
  select array['api_key', 'api_secret', 'admin_pin']
$fn$;
revoke execute on function public.counter_tse_secret_keys() from public, anon, authenticated;

create or replace function public.counter_tse_secret_name(p_workspace_id uuid, p_key text)
returns text language sql immutable set search_path = public as $fn$
  select 'counter_tse:' || p_workspace_id::text || ':' || p_key
$fn$;
revoke execute on function public.counter_tse_secret_name(uuid, text) from public, anon, authenticated;

-- The owner connects the business's TSS: its id, test or live, and the secrets. A blank secret keeps the one stored.
create or replace function public.counter_tse_connect_v1(p_workspace_id uuid, p_tss_id uuid, p_environment text, p_secrets jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public, vault as $fn$
declare
  v_me uuid;
  v_key text;
  v_value text;
  v_name text;
  v_id uuid;
  v_config jsonb := '{}'::jsonb;
  v_had jsonb;
begin
  if not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner connects the business''s TSE');
  end if;
  if p_tss_id is null or coalesce(p_environment, '') not in ('test', 'live')
     or (p_secrets is not null and jsonb_typeof(p_secrets) <> 'object') then
    perform public.refuse('DKL02', '{"reason": "tse_connection"}'::jsonb, 'a TSE connection names its TSS, test or live, and its secrets');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  select config into v_had from public.counter_tse_connections where workspace_id = p_workspace_id;
  v_config := coalesce(v_had, '{}'::jsonb);
  foreach v_key in array public.counter_tse_secret_keys() loop
    v_value := nullif(btrim(coalesce(p_secrets ->> v_key, '')), '');
    continue when v_value is null;
    v_name := public.counter_tse_secret_name(p_workspace_id, v_key);
    select id into v_id from vault.secrets where name = v_name;
    if v_id is null then
      perform vault.create_secret(v_value, v_name, 'DesKilo TSE credential');
    else
      perform vault.update_secret(v_id, v_value);
    end if;
    v_config := v_config || jsonb_build_object(v_key, 'vault');
  end loop;
  insert into public.counter_tse_connections (workspace_id, tss_id, environment, config, connected_by_member_id)
  values (p_workspace_id, p_tss_id, p_environment, v_config, v_me)
  on conflict (workspace_id) do update
    set tss_id = excluded.tss_id, environment = excluded.environment, config = excluded.config,
        connected_by_member_id = excluded.connected_by_member_id;
  return public.counter_tse_status_v1(p_workspace_id);
end;
$fn$;
revoke execute on function public.counter_tse_connect_v1(uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.counter_tse_connect_v1(uuid, uuid, text, jsonb) to authenticated;

-- What the connection is, never a secret: whether one is made, its TSS and environment, which secrets are set, its tills.
create or replace function public.counter_tse_status_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.counter_tse_connections;
begin
  if not public.has_permission(p_workspace_id, 'manageSites') then
    perform public.refuse('DKN01', null, 'only who manages the sites reads the TSE connection');
  end if;
  select * into v_row from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then
    return jsonb_build_object('connected', false);
  end if;
  return jsonb_build_object(
    'connected', true,
    'provider', v_row.provider,
    'tss_id', v_row.tss_id,
    'environment', v_row.environment,
    'secrets_set', coalesce((select jsonb_agg(k order by k) from jsonb_object_keys(v_row.config) k), '[]'::jsonb),
    'clients', (select count(*) from public.counter_tse_clients c where c.workspace_id = p_workspace_id),
    'open_outages', (select count(*) from public.counter_tse_outages o where o.workspace_id = p_workspace_id and o.ended_at is null));
end;
$fn$;
revoke execute on function public.counter_tse_status_v1(uuid) from public, anon;
grant execute on function public.counter_tse_status_v1(uuid) to authenticated;

-- The owner disconnects: the secrets leave Vault and the connection goes; what was signed stays.
create or replace function public.counter_tse_disconnect_v1(p_workspace_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public, vault as $fn$
begin
  if not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner disconnects the business''s TSE');
  end if;
  delete from vault.secrets where name like public.counter_tse_secret_name(p_workspace_id, '%');
  delete from public.counter_tse_connections where workspace_id = p_workspace_id;
  return jsonb_build_object('connected', false);
end;
$fn$;
revoke execute on function public.counter_tse_disconnect_v1(uuid) from public, anon;
grant execute on function public.counter_tse_disconnect_v1(uuid) to authenticated;

-- For the edge function only: the connection with its secrets in plain text. No client role can call it.
create or replace function public.counter_tse_credentials_resolved(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, vault as $fn$
declare
  v_row public.counter_tse_connections;
  v_out jsonb;
  v_key text;
  v_secret text;
begin
  select * into v_row from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then return null; end if;
  v_out := jsonb_build_object('provider', v_row.provider, 'tss_id', v_row.tss_id, 'environment', v_row.environment);
  foreach v_key in array public.counter_tse_secret_keys() loop
    select decrypted_secret into v_secret from vault.decrypted_secrets
     where name = public.counter_tse_secret_name(p_workspace_id, v_key);
    v_out := v_out || jsonb_build_object(v_key, coalesce(v_secret, ''));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.counter_tse_credentials_resolved(uuid) from public, anon, authenticated;
grant execute on function public.counter_tse_credentials_resolved(uuid) to service_role;

-- ── 2. a client per till ────────────────────────────────────────────────────────────────────────────────────────
create table public.counter_tse_clients (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  till_id uuid not null,
  client_id uuid not null unique,
  serial_number text check (serial_number is null or char_length(serial_number) <= 200),
  primary key (workspace_id, till_id),
  foreign key (workspace_id, till_id) references public.counter_tills (workspace_id, id)
);
select public.ensure_system_columns('counter_tse_clients');
select public.ensure_table_guards('public.counter_tse_clients', array['manageSites']);

-- For the edge function: the till's client once fiskaly registered it.
create or replace function public.counter_tse_client_v1(p_workspace_id uuid, p_till_id uuid, p_client_id uuid, p_serial text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
begin
  insert into public.counter_tse_clients (workspace_id, till_id, client_id, serial_number)
  values (p_workspace_id, p_till_id, p_client_id, nullif(p_serial, ''))
  on conflict (workspace_id, till_id) do update set serial_number = coalesce(excluded.serial_number, public.counter_tse_clients.serial_number);
  return (select jsonb_build_object('till_id', c.till_id, 'client_id', c.client_id, 'serial_number', c.serial_number)
            from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = p_till_id);
end;
$fn$;
revoke execute on function public.counter_tse_client_v1(uuid, uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.counter_tse_client_v1(uuid, uuid, uuid, text) to service_role;

-- ── 3. the transactions and the outages ─────────────────────────────────────────────────────────────────────────
create table public.counter_tse_outages (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  till_id uuid not null,
  started_at timestamptz not null,
  ended_at timestamptz,
  reason text not null check (char_length(reason) between 1 and 500),
  unique (workspace_id, id),
  foreign key (workspace_id, till_id) references public.counter_tills (workspace_id, id)
);
select public.ensure_system_columns('counter_tse_outages');
select public.ensure_table_guards('public.counter_tse_outages', array['manageSites']);
create unique index counter_tse_outages_one_open on public.counter_tse_outages (workspace_id, till_id) where ended_at is null;

create table public.counter_tse_transactions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  receipt_id uuid not null,
  draft_revision int not null check (draft_revision >= 1),
  till_id uuid not null,
  tx_id uuid not null unique default gen_random_uuid(),
  state text not null default 'requested' check (state in ('requested', 'unknown', 'signed', 'failed')),
  signed_data jsonb not null,
  tx_number bigint,
  time_start timestamptz,
  time_end timestamptz,
  signature_value text check (signature_value is null or char_length(signature_value) <= 2000),
  signature_algorithm text check (signature_algorithm is null or char_length(signature_algorithm) <= 100),
  signature_counter bigint,
  public_key text check (public_key is null or char_length(public_key) <= 2000),
  tss_serial_number text check (tss_serial_number is null or char_length(tss_serial_number) <= 200),
  client_serial_number text check (client_serial_number is null or char_length(client_serial_number) <= 200),
  qr_code_data text check (qr_code_data is null or char_length(qr_code_data) <= 4000),
  failure_reason text check (failure_reason is null or char_length(failure_reason) <= 500),
  outage_id uuid,
  check ((state = 'signed') = (tx_number is not null and signature_value is not null and time_end is not null)),
  check ((state = 'failed') = (failure_reason is not null)),
  unique (workspace_id, receipt_id, draft_revision),
  foreign key (workspace_id, receipt_id) references public.counter_receipts (workspace_id, id),
  foreign key (workspace_id, till_id) references public.counter_tills (workspace_id, id),
  foreign key (workspace_id, outage_id) references public.counter_tse_outages (workspace_id, id)
);
select public.ensure_system_columns('counter_tse_transactions');
select public.ensure_table_guards('public.counter_tse_transactions');

-- A signed or a failed transaction is what the receipt cites: never changed, never deleted (the system columns move).
create or replace function public.counter_tse_transactions_final_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if old.state in ('signed', 'failed') then
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', old.state),
      'a signed or a failed TSE transaction is kept as it is');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$fn$;
revoke execute on function public.counter_tse_transactions_final_guard() from public, anon, authenticated;
create trigger counter_tse_transactions_final_guard before update or delete on public.counter_tse_transactions
  for each row execute function public.counter_tse_transactions_final_guard();

-- The VAT rate as the TSE names it (fiskaly SIGN DE v2, standard_v1: NORMAL 19, REDUCED_1 7, SPECIAL_RATE_1 10.7,
-- SPECIAL_RATE_2 5.5, NULL 0); null for a rate it has no name for.
create or replace function public.counter_tse_vat_rate(p_percent numeric)
returns text language sql immutable set search_path = public as $fn$
  select case p_percent when 19 then 'NORMAL' when 7 then 'REDUCED_1' when 10.7 then 'SPECIAL_RATE_1'
                        when 5.5 then 'SPECIAL_RATE_2' when 0 then 'NULL' end
$fn$;
revoke execute on function public.counter_tse_vat_rate(numeric) from public, anon, authenticated;

-- An amount in minor units as the TSE takes it: a decimal with two places, as text.
create or replace function public.counter_tse_amount(p_minor bigint)
returns text language sql immutable set search_path = public as $fn$
  select to_char(p_minor / 100.0, 'FM999999999990.00')
$fn$;
revoke execute on function public.counter_tse_amount(bigint) from public, anon, authenticated;

-- What a receipt's lines amount to per VAT rate, as the TSE takes it: what begin signs and what the gate checks at the
-- finalize, from the same lines by the same rule.
create or replace function public.counter_tse_vat_amounts(p_workspace_id uuid, p_receipt_id uuid)
returns jsonb language sql stable set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('vat_rate', public.counter_tse_vat_rate(r.vat_percent),
                                               'amount', public.counter_tse_amount(r.gross)) order by r.vat_percent desc), '[]'::jsonb)
    from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent, sum(x.gross_minor)::bigint gross
            from public.counter_receipt_lines x where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id
           group by 1) r
$fn$;
revoke execute on function public.counter_tse_vat_amounts(uuid, uuid) from public, anon, authenticated;

-- The cashier's till asks for the sale's signature before the finalize, with the tenders it will finalize with: the
-- transaction of the draft at this revision, made once (the same answer when asked again), and what is to be signed.
-- Called as the cashier, by the edge function, which then speaks to the TSE and records the outcome.
create or replace function public.counter_tse_begin_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision int, p_tenders jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_till uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_vat jsonb;
  v_pay jsonb;
  v_unnamed numeric;
  v_sum bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  select * into v_rec from public.counter_receipts r where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    perform public.refuse('DKL04', '{"reason": "tse_draft"}'::jsonb, 'a sale is signed while it is a draft');
  end if;
  if v_rec.revision <> p_expected_revision then
    perform public.refuse('DKL10', jsonb_build_object('reason', 'revision', 'revision', v_rec.revision), 'the draft moved');
  end if;
  select s.till_id into v_till from public.counter_till_sessions s
   where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if v_till is null then
    perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'a sale is signed at the till of its session');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.draft_revision = v_rec.revision;
  if v_tx.id is null then
    -- what is signed: the amounts per VAT rate of the draft's lines, and per payment type of the tenders it will take
    select min(l.vat_percent) filter (where public.counter_tse_vat_rate(l.vat_percent) is null) into v_unnamed
      from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent from public.counter_receipt_lines x
             where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id) l;
    if v_unnamed is not null then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'tse_vat_rate', 'vat_percent', trim_scale(v_unnamed)::text),
        'the TSE knows no such VAT rate');
    end if;
    v_vat := public.counter_tse_vat_amounts(p_workspace_id, p_receipt_id);
    if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0
       or exists (select 1 from jsonb_array_elements(p_tenders) e
                   where coalesce(e ->> 'kind', '') not in ('cash', 'card', 'other')
                      or coalesce(e ->> 'amount_minor', '') !~ '^[0-9]{1,15}$' or (e ->> 'amount_minor')::bigint <= 0) then
      perform public.refuse('DKL02', '{"reason": "tse_tenders"}'::jsonb, 'a sale is signed with the tenders it takes');
    end if;
    select sum((e ->> 'amount_minor')::bigint) into v_sum from jsonb_array_elements(p_tenders) e;
    -- what is paid is what the lines amount to: the TSE signs one sale, never a part of it
    if v_sum <> coalesce((select sum(x.gross_minor) from public.counter_receipt_lines x
                           where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id), 0) then
      perform public.refuse('DKL06', '{"reason": "tender_sum"}'::jsonb, 'the tenders pay what the sale amounts to');
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                                 'currency_code', v_rec.currency) order by p.payment_type), '[]'::jsonb)
      into v_pay
      from (select case when e ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end payment_type,
                   sum((e ->> 'amount_minor')::bigint)::bigint amount
              from jsonb_array_elements(p_tenders) e group by 1) p;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                               'tendered_minor', v_sum))
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', v_tx.receipt_id, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data - 'tendered_minor')),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$fn$;
revoke execute on function public.counter_tse_begin_v1(uuid, uuid, int, jsonb) from public, anon;
grant execute on function public.counter_tse_begin_v1(uuid, uuid, int, jsonb) to authenticated;

-- What the receipt carries of a transaction: the TSE's values as it returned them (Nr. 2.4.4), or the outage.
create or replace function public.counter_tse_block(p_tx public.counter_tse_transactions)
returns jsonb language sql stable set search_path = public as $fn$
  select jsonb_strip_nulls(jsonb_build_object(
    'state', p_tx.state, 'tx_id', p_tx.tx_id, 'number', p_tx.tx_number,
    'time_start', p_tx.time_start, 'time_end', p_tx.time_end,
    'signature', p_tx.signature_value, 'signature_counter', p_tx.signature_counter, 'algorithm', p_tx.signature_algorithm,
    'public_key', p_tx.public_key, 'tss_serial_number', p_tx.tss_serial_number,
    'client_serial_number', p_tx.client_serial_number, 'qr_code_data', p_tx.qr_code_data,
    'failure', p_tx.failure_reason))
$fn$;
revoke execute on function public.counter_tse_block(public.counter_tse_transactions) from public, anon, authenticated;

-- For the edge function: what the TSE answered. requested -> unknown | signed | failed; unknown -> signed | failed |
-- unknown; signed and failed are final (the same outcome recorded again answers the same). A failure opens its till's
-- outage, a signature closes it.
create or replace function public.counter_tse_record_v1(p_workspace_id uuid, p_tx_id uuid, p_state text, p_answer jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_tx public.counter_tse_transactions;
  v_outage uuid;
begin
  select * into v_tx from public.counter_tse_transactions t where t.workspace_id = p_workspace_id and t.tx_id = p_tx_id for update;
  if v_tx.id is null then
    perform public.refuse('DKL02', '{"reason": "tse_tx"}'::jsonb, 'no such TSE transaction');
  end if;
  if coalesce(p_state, '') not in ('unknown', 'signed', 'failed') then
    perform public.refuse('DKL02', '{"reason": "tse_state"}'::jsonb, 'a TSE transaction ends signed or failed, or is unknown');
  end if;
  if v_tx.state in ('signed', 'failed') then
    if v_tx.state = p_state then
      return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', true);
    end if;
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', v_tx.state), 'this TSE transaction is final');
  end if;
  if p_state = 'signed' then
    update public.counter_tse_transactions set
      state = 'signed',
      tx_number = (p_answer ->> 'number')::bigint,
      time_start = to_timestamp((p_answer ->> 'time_start')::double precision),
      time_end = to_timestamp((p_answer ->> 'time_end')::double precision),
      signature_value = p_answer #>> '{signature,value}',
      signature_algorithm = p_answer #>> '{signature,algorithm}',
      signature_counter = (p_answer #>> '{signature,counter}')::bigint,
      public_key = p_answer #>> '{signature,public_key}',
      tss_serial_number = p_answer ->> 'tss_serial_number',
      client_serial_number = p_answer ->> 'client_serial_number',
      qr_code_data = p_answer ->> 'qr_code_data'
     where id = v_tx.id returning * into v_tx;
    update public.counter_tse_outages set ended_at = coalesce(v_tx.time_end, now())
     where workspace_id = p_workspace_id and till_id = v_tx.till_id and ended_at is null;
  elsif p_state = 'failed' then
    select o.id into v_outage from public.counter_tse_outages o
     where o.workspace_id = p_workspace_id and o.till_id = v_tx.till_id and o.ended_at is null;
    if v_outage is null then
      insert into public.counter_tse_outages (workspace_id, till_id, started_at, reason)
      values (p_workspace_id, v_tx.till_id, now(), left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500))
      returning id into v_outage;
    end if;
    update public.counter_tse_transactions set state = 'failed', outage_id = v_outage,
           failure_reason = left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500)
     where id = v_tx.id returning * into v_tx;
  else
    update public.counter_tse_transactions set state = 'unknown' where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', false);
end;
$fn$;
revoke execute on function public.counter_tse_record_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.counter_tse_record_v1(uuid, uuid, text, jsonb) to service_role;

-- ── 4. the gate: a German sale under a register obligation is final only signed, or with its outage recorded ──────
create or replace function public.counter_receipts_tse_gate()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_country text;
  v_regime text;
  v_tx public.counter_tse_transactions;
  v_paid jsonb;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id;
  v_regime := coalesce(public.setting_value(new.workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_country is distinct from 'DE' or v_regime <> 'register_required' then return new; end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.draft_revision = old.revision
     and t.state in ('signed', 'failed');
  -- what the tenders pay, per payment type, as the transaction signed it
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', new.currency) order by p.payment_type), '[]'::jsonb)
    into v_paid
    from (select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end payment_type, sum(t.amount_minor)::bigint amount
            from public.counter_tenders t where t.workspace_id = new.workspace_id and t.receipt_id = new.id
           group by 1) p;
  -- signed is what is final: the same amounts per payment type and per VAT rate, from the lines as they are now
  if v_tx.id is null or v_tx.signed_data -> 'amounts_per_payment_type' <> v_paid
     or v_tx.signed_data -> 'amounts_per_vat_rate' <> public.counter_tse_vat_amounts(new.workspace_id, new.id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', v_country),
      'a German sale is final once the TSE signed it, or with its outage recorded');
  end if;
  new.frozen := new.frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx));
  return new;
end;
$fn$;
revoke execute on function public.counter_receipts_tse_gate() from public, anon, authenticated;
create trigger counter_receipts_tse_gate before update on public.counter_receipts
  for each row execute function public.counter_receipts_tse_gate();

-- ── 5. the registry: the German register_required rows the adapter supports ────────────────────────────────────
-- restates 0894
create or replace function public.counter_adapters()
returns text[] language sql immutable set search_path = public as $fn$
  select array['counter_receipt_v1', 'fiskaly_sign_de_v2']
$fn$;
revoke execute on function public.counter_adapters() from public, anon, authenticated;

update public.counter_country_operations
   set adapter = 'fiskaly_sign_de_v2', outcome = 'supported', reason = '',
       evidence = 'pgTAP 671 (a German sale under a register obligation is final signed, or with its outage recorded; never unsigned)'
 where country_code = 'DE' and regime = 'register_required' and operation in ('issue_receipt', 'reconcile_tender', 'sign_fiscal');

select public.set_deskilo_schema_version(1068);
