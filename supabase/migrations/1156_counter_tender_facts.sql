-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a cash tender keeps the cash given and the change; a card tender keeps what was authorised beside what was captured)
--
-- #4971 -- what a tender was, beside what it counts: a cash tender keeps the cash handed over and the change given back,
-- a card tender the amount the provider authorised beside the amount captured (its `amount_minor`, which is what counts
-- toward the total). The gross, the lines, the tax and the drawer's cash are unchanged: the drawer keeps the amount (cash
-- given minus change), the change never counts, and an authorised amount above the capture is released, never revenue.
-- One record, the tender's, is what the drawer, the receipt and the reconciliation read.

alter table public.counter_tenders
  add column cash_given_minor bigint,
  add column change_minor bigint,
  add column authorized_minor bigint;
-- audience: all row readers (the tender's own facts, read with its amount)

-- cash facts on a cash tender only, never short of its amount, and the change exactly what is over
alter table public.counter_tenders add constraint counter_tenders_cash_facts check (
  (cash_given_minor is null and change_minor is null)
  or (kind = 'cash' and cash_given_minor >= amount_minor and change_minor = cash_given_minor - amount_minor));

-- an authorised amount on a card tender only, never below what it captured
alter table public.counter_tenders add constraint counter_tenders_authorized check (
  authorized_minor is null or (kind = 'card' and authorized_minor >= amount_minor));

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- the authorised amount is written by the answer, as its state is: the tender guard lets it change with them
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_frozen_guard()'::regprocedure);
  v_new := replace(v_def, $o$array['state', 'provider_ref', 'reconciliation', 'resolved_at', 'resolved_by_member_id']$o$,
                          $n$array['state', 'provider_ref', 'reconciliation', 'resolved_at', 'resolved_by_member_id', 'authorized_minor']$n$);
  if v_new = v_def or position($o$array['state', 'provider_ref', 'reconciliation', 'resolved_at', 'resolved_by_member_id']$o$ in v_def) = 0 then
    raise exception '1156: counter_frozen_guard tender anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- the finalize takes the cash given with a cash tender (optional; never short of the tender), and keeps it with the change
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_receipt_finalize_v1(uuid, uuid, uuid, int, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;$o$,
    $n$      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    -- #4971: the cash handed over, with a cash tender only, never short of it
    if v_t ? 'cash_given_minor' and (v_kind <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;$n$);
  if v_new is null then raise exception '1156: counter_receipt_finalize_v1 check anchor not found' using errcode = 'P0001'; end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $o$    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me);$o$,
    $n$    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id,
                                        cash_given_minor, change_minor)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);$n$);
  if v_new is null then raise exception '1156: counter_receipt_finalize_v1 insert anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

-- an offline sale's tender carries the cash given it was made with (already checked against its total and change);
-- whole, as its third change since 0944 (a function takes at most two anchored patches)
-- restates 0944: 1 of 184 lines change
CREATE OR REPLACE FUNCTION public.counter_offline_sync_v1(p_workspace_id uuid, p_session_id uuid, p_offline_since timestamp with time zone, p_sales jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_sess public.counter_till_sessions;
  v_max_minutes int;
  v_max_sales int;
  v_tolerance int;
  v_digits int;
  v_cur text;
  e jsonb;
  l jsonb;
  v_seq int;
  v_req uuid;
  v_at timestamptz;
  v_given bigint;
  v_change bigint;
  v_body jsonb;
  v_digest text;
  v_old public.counter_offline_sales;
  v_reason text;
  v_draft jsonb;
  v_final jsonb;
  v_total bigint;
  v_item public.services;
  v_price numeric;
  v_results jsonb := '[]'::jsonb;
  v_accepted int := 0;
  v_refused int := 0;
  v_row public.counter_offline_sales;
  v_dev uuid;
  v_devs uuid[] := '{}';
  v_base numeric;
  v_body_total bigint;
begin
  v_me := public.counter_offline_actor(p_workspace_id);
  if p_session_id is null or p_offline_since is null or coalesce(jsonb_typeof(p_sales), '') <> 'array'
     or jsonb_array_length(p_sales) not between 1 and 200 then
    perform public.refuse('DKL02', null, 'offline_sale');
  end if;
  -- two devices of one session sync one after the other; a close (for update) waits for this transaction
  perform pg_advisory_xact_lock(hashtextextended('counter_offline:' || p_session_id::text, 0));
  select * into v_sess from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for share;
  -- as a sale on the till is: whoever works the till of this business may send into its open session (the cash belongs to the session)
  if v_sess.id is null then
    raise exception 'not allowed to send sales for this session' using errcode = 'DKN01';
  end if;
  v_max_minutes := coalesce((public.setting_value(p_workspace_id, 'counter.offline_max_minutes') #>> '{}')::int, 240);
  v_max_sales := coalesce((public.setting_value(p_workspace_id, 'counter.offline_max_sales') #>> '{}')::int, 200);
  v_tolerance := coalesce((public.setting_value(p_workspace_id, 'counter.offline_price_tolerance_percent') #>> '{}')::int, 0);
  select upper(w.currency_code) into v_cur from public.workspaces w where w.id = p_workspace_id;
  v_digits := public.currency_minor_digits(v_cur);
  for e in select value from jsonb_array_elements(p_sales) loop
    if jsonb_typeof(e) <> 'object' or coalesce(jsonb_typeof(e -> 'body'), '') <> 'object' then
      perform public.refuse('DKL02', null, 'offline_sale');
    end if;
    begin
      v_seq := (e ->> 'seq')::int;
      v_req := (e ->> 'request_id')::uuid;
      v_at := (e ->> 'occurred_at')::timestamptz;
      v_given := (e ->> 'cash_given_minor')::bigint;
      v_change := (e ->> 'change_minor')::bigint;
      v_dev := coalesce(nullif(e ->> 'device_id', ''), '00000000-0000-0000-0000-000000000000')::uuid;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or numeric_value_out_of_range then
      perform public.refuse('DKL02', null, 'offline_sale');
    end;
    if v_seq is null or v_seq < 1 or v_req is null or v_at is null or v_given is null or v_given < 0 or v_change is null
       or v_change < 0 or v_change > v_given then
      perform public.refuse('DKL02', null, 'offline_sale');
    end if;
    v_body := e -> 'body';
    v_digest := md5(p_session_id::text || '|' || v_seq || '|' || v_req || '|' || v_at::text || '|' || v_given || '|' || v_change || '|' || v_body::text
                      || case when v_dev = '00000000-0000-0000-0000-000000000000'::uuid then '' else '|' || v_dev::text end);
    v_devs := v_devs || v_dev;
    -- a sale already received answers what it answered; other content under its request id, or its number under another request, is refused
    select * into v_old from public.counter_offline_sales o
     where o.workspace_id = p_workspace_id and (o.request_id = v_req or (o.till_session_id = p_session_id and o.device_id = v_dev and o.seq = v_seq));
    if v_old.id is not null then
      if v_old.request_id <> v_req or v_old.digest <> v_digest or v_old.till_session_id <> p_session_id or v_old.device_id <> v_dev then
        raise exception 'this request id or sequence number already holds another sale' using errcode = 'DKL16',
          detail = jsonb_build_object('seq', v_seq)::text;
      end if;
      v_results := v_results || jsonb_build_array(jsonb_build_object('seq', v_old.seq, 'request_id', v_old.request_id, 'state', v_old.state,
        'receipt_id', v_old.receipt_id, 'number', v_old.number, 'reason', v_old.reason, 'replayed', true));
      continue;
    end if;
    -- the cash taken is bounded by what the sale's own lines price to (and the price tolerance): a refused sale's cash stays in the
    -- drawer count, so it can never be more than what was sold
    v_body_total := public.counter_offline_body_total(p_workspace_id, v_body, v_digits);
    if v_body_total is null or v_given - v_change > ceil(v_body_total * (100 + v_tolerance) / 100.0) then
      perform public.refuse('DKL02', null, 'offline_cash');
    end if;
    v_reason := null;
    v_total := null;
    v_draft := null;
    -- a closed session is counted: nothing new is recorded against it, not even a refusal whose cash would change its figures
    if v_sess.state <> 'open' then
      raise exception 'open the till first' using errcode = 'DKL12', detail = '{"reason": "session"}';
    elsif v_at > now() then
      v_reason := 'clock';
    elsif v_at < v_sess.opened_at or p_offline_since < v_sess.opened_at then
      v_reason := 'before_session';
    elsif v_at > p_offline_since + make_interval(mins => v_max_minutes) then
      v_reason := 'too_long';
    elsif (select count(*) from public.counter_offline_sales o where o.till_session_id = p_session_id and o.state = 'accepted') >= v_max_sales then
      v_reason := 'too_many';
    elsif coalesce(nullif(v_body ->> 'price_basis', ''), 'gross') <> 'gross' then
      v_reason := 'price';
    end if;
    -- the items and their prices
    if v_reason is null and coalesce(jsonb_typeof(v_body -> 'lines'), '') = 'array' then
      for l in select value from jsonb_array_elements(v_body -> 'lines') loop
        if jsonb_typeof(l) <> 'object' or coalesce(l ->> 'item_id', '') = '' then
          v_reason := 'item';
          exit;
        end if;
        begin
          select * into v_item from public.services s where s.id = (l ->> 'item_id')::uuid and s.workspace_id = p_workspace_id;
        exception when invalid_text_representation then v_item := null;
        end;
        if v_item.id is null or not v_item.active then
          v_reason := 'item';
          exit;
        end if;
        -- the price of one base unit, whatever way the base quantity is written ('1', '1.0', '10')
        if coalesce(l ->> 'unit_price', '') <> '' then
          begin
            v_base := coalesce(nullif(l ->> 'base_quantity', ''), '1')::numeric;
            v_price := case when v_base > 0 then (l ->> 'unit_price')::numeric / v_base * (10::numeric ^ v_digits) end;
          exception when invalid_text_representation or numeric_value_out_of_range or division_by_zero then v_price := null;
          end;
          if v_price is null or abs(v_price - v_item.price_cents) * 100 > v_tolerance * v_item.price_cents then
            v_reason := 'price';
            exit;
          end if;
        end if;
      end loop;
    end if;
    -- the sale itself, through the ordinary commands, in its own sub-transaction: a refusal leaves nothing but its record
    if v_reason is null then
      begin
        perform set_config('deskilo.counter_offline_sync', 'on', true);
        v_draft := public.counter_receipt_draft_v1(p_workspace_id, v_req, null, null,
          v_body || jsonb_build_object('till_id', v_sess.till_id, 'source_kind', 'offline_till', 'source_ref', case when v_dev = '00000000-0000-0000-0000-000000000000'::uuid
                                          then p_session_id::text || ':' || v_seq::text
                                          else p_session_id::text || ':' || v_dev::text || ':' || v_seq::text end));
        v_total := (v_draft #>> '{totals,gross_minor}')::bigint;
        if v_given < v_total or v_change <> v_given - v_total then
          perform public.refuse('DKL06', null, 'tender_sum');
        end if;
        v_final := public.counter_receipt_finalize_v1(p_workspace_id, md5(v_req::text || ':finalize')::uuid, (v_draft ->> 'receipt_id')::uuid, (v_draft ->> 'revision')::int,
          jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', v_total, 'cash_given_minor', v_given)));
        insert into public.counter_offline_sales (workspace_id, till_session_id, device_id, seq, request_id, digest, occurred_at, offline_since, state,
                                                  receipt_id, number, total_minor, cash_given_minor, change_minor, body, synced_by_member_id)
        values (p_workspace_id, p_session_id, v_dev, v_seq, v_req, v_digest, v_at, p_offline_since, 'accepted',
                (v_draft ->> 'receipt_id')::uuid, v_final ->> 'number', v_total, v_given, v_change, v_body, v_me)
        returning * into v_row;
      -- the refusals of the commands (the DK codes of the counter and the stock); anything else is a fault and stops the call
      exception when sqlstate 'DKG01' or sqlstate 'DKG02' or sqlstate 'DKG03' or sqlstate 'DKG04' or sqlstate 'DKG05' or sqlstate 'DKG06' or sqlstate 'DKG07' or sqlstate 'DKG08' or sqlstate 'DKG09' or sqlstate 'DKG10' or sqlstate 'DKG11' or sqlstate 'DKG12' or sqlstate 'DKG13' or sqlstate 'DKG15' or sqlstate 'DKG16' or sqlstate 'DKG17' or sqlstate 'DKG18' or sqlstate 'DKG19' or sqlstate 'DKG20' or sqlstate 'DKG21' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG24' or sqlstate 'DKG25' or sqlstate 'DKG26' or sqlstate 'DKGZZ' or sqlstate 'DKL01' or sqlstate 'DKL02' or sqlstate 'DKL03' or sqlstate 'DKL04' or sqlstate 'DKL05' or sqlstate 'DKL06' or sqlstate 'DKL07' or sqlstate 'DKL08' or sqlstate 'DKL09' or sqlstate 'DKL10' or sqlstate 'DKL11' or sqlstate 'DKL12' or sqlstate 'DKL13' or sqlstate 'DKL14' or sqlstate 'DKL15' or sqlstate 'DKL16' or sqlstate 'DKN01' then
        v_reason := case when sqlstate = 'DKL06' and sqlerrm = 'tender_sum' then 'cash' else 'refused:' || sqlstate end;
        v_row := null;
      end;
    end if;
    if v_row.id is not null and v_reason is null then
      v_accepted := v_accepted + 1;
      v_results := v_results || jsonb_build_array(jsonb_build_object('seq', v_seq, 'request_id', v_req, 'state', 'accepted',
        'receipt_id', v_row.receipt_id, 'number', v_row.number, 'reason', null, 'replayed', false));
    else
      insert into public.counter_offline_sales (workspace_id, till_session_id, device_id, seq, request_id, digest, occurred_at, offline_since, state, reason,
                                                cash_given_minor, change_minor, body, synced_by_member_id)
      values (p_workspace_id, p_session_id, v_dev, v_seq, v_req, v_digest, v_at, p_offline_since, 'refused', v_reason, v_given, v_change, v_body, v_me);
      v_refused := v_refused + 1;
      v_results := v_results || jsonb_build_array(jsonb_build_object('seq', v_seq, 'request_id', v_req, 'state', 'refused',
        'receipt_id', null, 'number', null, 'reason', v_reason, 'replayed', false));
    end if;
    v_row := null;
  end loop;
  return jsonb_build_object('results', v_results, 'gaps', public.counter_offline_gaps(p_session_id, v_devs), 'accepted', v_accepted, 'refused', v_refused);
end;
$function$;
revoke execute on function public.counter_offline_sync_v1(uuid, uuid, timestamptz, jsonb) from public, anon;

-- the answer of a card authorization may name what the provider authorised (at least the amount; absent: the amount)
-- restates 0895 with p_authorized_minor
drop function if exists public.counter_tender_resolve_v1(uuid, uuid, uuid, text, text);
create or replace function public.counter_tender_resolve_v1(
  p_workspace_id uuid, p_request_id uuid, p_tender_id uuid, p_outcome text, p_provider_ref text, p_authorized_minor bigint default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_tender public.counter_tenders;
  v_rec public.counter_receipts;
  v_recon text;
  v_result jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_tender_id is null or p_outcome not in ('accepted', 'refused', 'unknown') or char_length(coalesce(p_provider_ref, '')) > 200 then
    raise exception 'an answer is recorded with a request id, a tender and its outcome' using errcode = 'DKL06', detail = 'tender_answer';
  end if;
  v_digest := md5(p_tender_id::text || '|' || p_outcome || '|' || coalesce(p_provider_ref, '') || '|' || coalesce(p_authorized_minor::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_tender_resolve', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_tender from public.counter_tenders t where t.id = p_tender_id and t.workspace_id = p_workspace_id and t.kind = 'card' for update;
  if v_tender.id is null then
    raise exception 'not a card tender of this business' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  -- from `unknown` only a person who may see the finances settles it: the cashier's own word is not the way out of a
  -- timeout (the provider's answer is read and entered by a supervisor, or arrives through a verified channel later)
  if v_tender.state = 'unknown' and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'an unknown authorization is settled by someone who may see the finances' using errcode = 'DKN01';
  end if;
  if v_tender.state not in ('requested', 'unknown') then
    raise exception 'this authorization is already settled' using errcode = 'DKL11';
  end if;
  if v_tender.state = 'unknown' and p_outcome = 'unknown' then
    raise exception 'this authorization is already unknown' using errcode = 'DKL11';
  end if;
  -- #4971: an authorised amount belongs to an accepted answer, and is never below what the tender captures
  if p_authorized_minor is not null and (p_outcome <> 'accepted' or p_authorized_minor < v_tender.amount_minor) then
    raise exception 'the authorised amount does not cover this tender' using errcode = 'DKL06', detail = 'authorized';
  end if;
  select * into v_rec from public.counter_receipts x where x.id = v_tender.receipt_id for update;
  v_recon := null;
  if p_outcome = 'accepted' and (v_rec.state <> 'draft' or v_rec.revision <> v_tender.offered_revision) then
    v_recon := 'needed';
  end if;
  -- the provider key is the request's own and is never overwritten: the provider's reference is kept beside it
  update public.counter_tenders set state = p_outcome, provider_ref = nullif(p_provider_ref, ''), resolved_by_member_id = v_me,
         reconciliation = v_recon, resolved_at = case when p_outcome = 'unknown' then null else now() end,
         authorized_minor = case when p_outcome = 'accepted' then coalesce(p_authorized_minor, v_tender.amount_minor) end
   where id = v_tender.id;
  v_result := jsonb_build_object('tender_id', v_tender.id, 'state', p_outcome, 'reconciliation', v_recon,
                                 'authorized_minor', case when p_outcome = 'accepted' then coalesce(p_authorized_minor, v_tender.amount_minor) end,
                                 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_tender_resolve', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_tender_resolve_v1(uuid, uuid, uuid, text, text, bigint) from public, anon;
grant execute on function public.counter_tender_resolve_v1(uuid, uuid, uuid, text, text, bigint) to authenticated;

select public.set_deskilo_schema_version(1156);
