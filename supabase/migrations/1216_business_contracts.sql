-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new command and three gates that open wider; an app of the last release does not call the command, and every
--  call it makes is answered as before for a lease and a rented room)
--
-- #5203 PR 2 -- a cost the business pays itself (the telephone, the internet, an insurance) is a contract, like the
-- lease (0474) and the rented room (0515): its schedule is the space's, origin `workspace_contract`, and its
-- occurrences are EXPECTED obligations the supplier's bill is matched to, never a member's outlay.
--
--   * `save_business_contract_v1(p_workspace_id, p_contract, p_request_id)`: saves the contract's schedule with its
--     supplier, title, amount, rhythm (unit and every), start, and its end or its count. The schedule is its own
--     contract: contract_id is its own id. It is active from its start, the sweep (behind `scheduledExpenses`) makes
--     its occurrences, and nobody confirms them: confirm_expense_occurrence refuses a contract's occurrence (0474) and
--     no member account is credited. The member column names who set it up. Right managePurchases, gate `purchases`
--     and `scheduledExpenses` (owner decision of 19 Dec 2026 on #5203: no flag of its own). Replayed by its request
--     id. Refusals: DKN01 (no right), 0A000 (either flag off), DKX13 with the field in the detail (supplier, title,
--     amount, rhythm, dates, request).
--   * `match_purchase_commitments_v1`, `accept_commitment_variance_v1`: their gate takes `scheduledExpenses` beside
--     `premisesLease` and `externalRooms` (anchored patch of the gate only, as 0515).
--   * `purchase_commitment_page_v1`: a business contract's id is read like a lease's or a rented room's (anchored
--     patch of the "unknown lease" check). It has no flag gate, nor has `reverse_commitment_match_v1`: neither
--     changes otherwise.

create or replace function public.save_business_contract_v1(
  p_workspace_id uuid, p_contract jsonb, p_request_id uuid
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_id uuid := gen_random_uuid();
  v_supplier uuid;
  v_title text := btrim(coalesce(p_contract ->> 'title', ''));
  v_amount bigint;
  v_unit text := coalesce(p_contract ->> 'unit', 'month');
  v_every int;
  v_count int;
  v_starts date;
  v_ends date;
begin
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'only whoever manages the purchases saves a contract of the business' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'purchases and scheduled expenses are switched on together for a contract' using errcode = '0A000';
  end if;
  if p_request_id is null or p_contract is null or jsonb_typeof(p_contract) <> 'object' then
    raise exception 'a contract is sent whole with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  -- every value is read as text first, so a malformed one is refused with its field, never cast blindly
  if coalesce(p_contract ->> 'supplier_id', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'a contract of the business names its supplier' using errcode = 'DKX13', detail = 'supplier';
  end if;
  v_supplier := (p_contract ->> 'supplier_id')::uuid;
  if not exists (select 1 from public.suppliers s
                  where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
    raise exception 'the supplier must be an active supplier of this space' using errcode = 'DKX13', detail = 'supplier';
  end if;
  if char_length(v_title) not between 1 and 80 then
    raise exception 'the title is 1 to 80 characters' using errcode = 'DKX13', detail = 'title';
  end if;
  if coalesce(p_contract ->> 'amount_cents', '') !~ '^[0-9]{1,9}$' then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  v_amount := (p_contract ->> 'amount_cents')::bigint;
  if v_amount <= 0 then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  if v_unit not in ('day', 'week', 'month', 'year')
     or coalesce(p_contract ->> 'every', '1') !~ '^[0-9]{1,3}$'
     or coalesce(p_contract ->> 'repeat_count', '1') !~ '^[0-9]{1,3}$' then
    raise exception 'the rhythm is a unit and an interval from 1 to 365' using errcode = 'DKX13', detail = 'rhythm';
  end if;
  v_every := coalesce((p_contract ->> 'every')::int, 1);
  v_count := (p_contract ->> 'repeat_count')::int;
  if v_every not between 1 and 365 or (v_count is not null and v_count not between 1 and 500) then
    raise exception 'the rhythm is a unit and an interval from 1 to 365' using errcode = 'DKX13', detail = 'rhythm';
  end if;
  if coalesce(p_contract ->> 'starts_on', '') !~ '^\d{4}-\d{2}-\d{2}$'
     or coalesce(p_contract ->> 'ends_on', '2000-01-01') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'the start is a day and the end, when there is one, too' using errcode = 'DKX13', detail = 'dates';
  end if;
  v_starts := (p_contract ->> 'starts_on')::date;
  v_ends := (p_contract ->> 'ends_on')::date;
  if v_ends is not null and v_ends < v_starts then
    raise exception 'the end lies before the start' using errcode = 'DKX13', detail = 'dates';
  end if;

  v_digest := md5(v_me::text || p_contract::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_save', v_digest);
  if v_done is not null then return v_done; end if;

  insert into public.expense_schedules
    (id, workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
     unit, every, repeat_count, status, next_due, origin, contract_id)
  values (v_id, p_workspace_id, v_me, v_supplier, v_title, left(btrim(coalesce(p_contract ->> 'description', '')), 500),
          v_amount::int, v_starts, v_ends, v_unit, v_every, v_count, 'active', v_starts,
          'workspace_contract', v_id);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_save', v_digest,
    jsonb_build_object('id', v_id, 'contract_id', v_id));
end;
$fn$;
revoke execute on function public.save_business_contract_v1(uuid, jsonb, uuid) from public, anon;
grant execute on function public.save_business_contract_v1(uuid, jsonb, uuid) to authenticated;

-- The bill of a business contract's supplier is matched like the lease's and the rented room's.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $migration$
declare
  v_def text;
  v_fn text;
begin
  foreach v_fn in array array[
    'public.match_purchase_commitments_v1(uuid, uuid, integer, jsonb, uuid)',
    'public.accept_commitment_variance_v1(uuid, uuid, uuid, integer, bigint, text, uuid)'] loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(v_fn::regprocedure),
      $o$             or public.feature_effective(p_workspace_id, 'externalRooms')) then$o$,
      $n$             or public.feature_effective(p_workspace_id, 'externalRooms')
             or public.feature_effective(p_workspace_id, 'scheduledExpenses')) then$n$);
    if v_def is null then raise exception '1216: % gate anchor missing', v_fn using errcode = 'P0001'; end if;
    execute v_def;
  end loop;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.purchase_commitment_page_v1(uuid, uuid, date, integer)'::regprocedure),
    $o$                      where rr.id = p_lease_id and rr.workspace_id = p_workspace_id) then$o$,
    $n$                      where rr.id = p_lease_id and rr.workspace_id = p_workspace_id)
     and not exists (select 1 from public.expense_schedules bc
                      where bc.id = p_lease_id and bc.contract_id = p_lease_id and bc.origin = 'workspace_contract'
                        and bc.workspace_id = p_workspace_id) then$n$);
  if v_def is null then raise exception '1216: purchase_commitment_page_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end
$migration$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1216);
