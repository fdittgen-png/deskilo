-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_purchase_commitments_v1(p_workspace_id uuid, p_purchase_id uuid, p_revision integer, p_matches jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  v_currency text;
  m jsonb;
  o public.expense_occurrences;
  s public.expense_schedules;
  l public.purchase_lines;
  v_amount bigint;
  v_occ_matched bigint;
  v_line_matched bigint;
  v_ids uuid[] := '{}';
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not (public.feature_effective(p_workspace_id, 'premisesLease')
             or public.feature_effective(p_workspace_id, 'externalRooms')
             or public.feature_effective(p_workspace_id, 'scheduledExpenses')) then
    raise exception 'purchases and the premises lease are switched off in this space';
  end if;
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'you may not link supplier bills';
  end if;
  if p_matches is null or jsonb_typeof(p_matches) <> 'array'
     or jsonb_array_length(p_matches) not between 1 and 50 then
    raise exception 'name between 1 and 50 occurrences to match';
  end if;
  v_digest := md5(v_me::text || p_purchase_id::text || coalesce(p_revision, 0)::text || p_matches::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'commitment_match', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then raise exception 'unknown purchase'; end if;
  if d.kind <> 'bill' or d.state not in ('pending', 'approved') then
    raise exception 'only a supplier bill awaiting approval or approved is matched';
  end if;
  if d.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if d.supplier_id is null then raise exception 'a bill needs its supplier'; end if;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  if d.currency <> v_currency then raise exception 'the bill is in another currency than the space'; end if;

  for m in select value from jsonb_array_elements(p_matches) loop
    v_amount := (m ->> 'allocated_cents')::bigint;
    if v_amount is null or v_amount <= 0 then raise exception 'the allocated amount must be positive'; end if;
    select * into o from public.expense_occurrences
     where id = (m ->> 'occurrence_id')::uuid and workspace_id = p_workspace_id for update;
    if o.id is null then raise exception 'unknown occurrence'; end if;
    select * into s from public.expense_schedules where id = o.schedule_id;
    if s.origin <> 'workspace_contract' then
      raise exception 'only the expected obligations of a contract are matched to a bill';
    end if;
    if s.supplier_id is distinct from d.supplier_id then
      raise exception 'the bill and the contract have the same lessor';
    end if;
    -- a line is named by its id or, as the app reads a bill, by its number
    select * into l from public.purchase_lines
     where purchase_id = d.id
       and ((m ? 'purchase_line_id' and id = (m ->> 'purchase_line_id')::uuid)
            or (m ? 'line_no' and line_no = (m ->> 'line_no')::int))
     for update;
    if l.id is null then raise exception 'unknown line of this bill'; end if;
    select coalesce(sum(x.allocated_cents), 0) into v_occ_matched
      from public.purchase_commitment_matches x where x.occurrence_id = o.id;
    if v_amount > o.amount_cents - v_occ_matched then
      raise exception 'the amount exceeds what the occurrence still expects';
    end if;
    select coalesce(sum(x.allocated_cents), 0) into v_line_matched
      from public.purchase_commitment_matches x where x.purchase_line_id = l.id;
    if v_amount > l.gross_cents - v_line_matched then
      raise exception 'the amount exceeds what is left of the line';
    end if;
    insert into public.purchase_commitment_matches
      (workspace_id, occurrence_id, purchase_id, purchase_line_id, kind, allocated_cents,
       currency, request_id, actor_member_id)
    values (p_workspace_id, o.id, d.id, l.id, 'match', v_amount, d.currency, p_request_id, v_me)
    returning id into v_id;
    v_ids := v_ids || v_id;
  end loop;

  return public.purchase_request_end(p_workspace_id, p_request_id, 'commitment_match', v_digest,
    jsonb_build_object('purchase_id', d.id, 'match_ids', to_jsonb(v_ids)));
end;
$function$
