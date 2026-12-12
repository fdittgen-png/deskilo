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
  if v_new is null then raise exception '1154: counter_receipt_finalize_v1 check anchor not found' using errcode = 'P0001'; end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $o$    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me);$o$,
    $n$    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id,
                                        cash_given_minor, change_minor)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);$n$);
  if v_new is null then raise exception '1154: counter_receipt_finalize_v1 insert anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

-- an offline sale's tender carries the cash given it was made with (already checked against its total and change)
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_offline_sync_v1(uuid, uuid, timestamptz, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', v_total)));$o$,
    $n$jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', v_total, 'cash_given_minor', v_given)));$n$);
  if v_new is null then raise exception '1154: counter_offline_sync_v1 tender anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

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
    raise exception 'an answer is recorded with a request id, a tender and its outcome' using errcode = '22023';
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

select public.set_deskilo_schema_version(1154);
