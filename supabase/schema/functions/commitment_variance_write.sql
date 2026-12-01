-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.commitment_variance_write(p_workspace_id uuid, p_occurrence_id uuid, p_purchase_id uuid, p_line_no integer, p_amount_cents bigint, p_reason text, p_request_id uuid, p_actor uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.purchase_documents;
  o public.expense_occurrences;
  s public.expense_schedules;
  l public.purchase_lines;
  v_occ_matched bigint;
  v_line_matched bigint;
  v_id uuid;
begin
  if p_amount_cents is null or p_amount_cents <= 0 then raise exception 'the difference must be positive'; end if;
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'state why the difference is accepted'; end if;
  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then raise exception 'unknown purchase'; end if;
  if d.kind <> 'bill' or d.state not in ('pending', 'approved') then
    raise exception 'only a supplier bill awaiting approval or approved is matched';
  end if;
  select * into o from public.expense_occurrences
   where id = p_occurrence_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown occurrence'; end if;
  select * into s from public.expense_schedules where id = o.schedule_id;
  if s.origin <> 'workspace_contract' then
    raise exception 'only the expected obligations of a contract are matched to a bill';
  end if;
  if s.supplier_id is distinct from d.supplier_id then
    raise exception 'the bill and the contract have the same lessor';
  end if;
  select * into l from public.purchase_lines where purchase_id = d.id and line_no = p_line_no for update;
  if l.id is null then raise exception 'unknown line of this bill'; end if;
  select coalesce(sum(x.allocated_cents), 0) into v_occ_matched
    from public.purchase_commitment_matches x where x.occurrence_id = o.id and x.kind <> 'variance'
      and not (x.kind = 'reversal' and exists (select 1 from public.purchase_commitment_matches v
                                                where v.id = x.original_match_id and v.kind = 'variance'));
  if v_occ_matched < o.amount_cents then
    raise exception 'match the occurrence in full before accepting a difference';
  end if;
  select coalesce(sum(x.allocated_cents), 0) into v_line_matched
    from public.purchase_commitment_matches x where x.purchase_line_id = l.id;
  if p_amount_cents > l.gross_cents - v_line_matched then
    raise exception 'the amount exceeds what is left of the line';
  end if;
  if exists (select 1 from public.purchase_commitment_matches x
              where x.occurrence_id = o.id and x.purchase_line_id = l.id and x.kind = 'variance'
                and not exists (select 1 from public.purchase_commitment_matches r where r.original_match_id = x.id)) then
    raise exception 'a difference is already accepted for this line';
  end if;
  insert into public.purchase_commitment_matches
    (workspace_id, occurrence_id, purchase_id, purchase_line_id, kind, allocated_cents, currency,
     reason, request_id, actor_member_id)
  values (p_workspace_id, o.id, d.id, l.id, 'variance', p_amount_cents, d.currency,
          left(btrim(p_reason), 300), p_request_id, p_actor)
  returning id into v_id;
  return v_id;
end;
$function$
