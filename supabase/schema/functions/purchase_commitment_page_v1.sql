-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_commitment_page_v1(p_workspace_id uuid, p_lease_id uuid, p_before date DEFAULT NULL::date, p_limit integer DEFAULT 24)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
  v_next date;
  v_limit int := least(greatest(coalesce(p_limit, 24), 1), 100);
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.members mem
                  where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid()
                    and mem.status = 'active') then
    raise exception 'not an active member';
  end if;
  if not (public.has_permission(p_workspace_id, 'viewFinances')
          or public.has_permission(p_workspace_id, 'managePurchases')
          or public.has_permission(p_workspace_id, 'manageLease')) then
    raise exception 'you may not read the commitments';
  end if;
  -- p_lease_id names a workspace contract: a lease, or (0515) a rented room.
  if not exists (select 1 from public.premises_leases l where l.id = p_lease_id and l.workspace_id = p_workspace_id)
     and not exists (select 1 from public.room_rentals rr
                      where rr.id = p_lease_id and rr.workspace_id = p_workspace_id)
     and not exists (select 1 from public.expense_schedules bc
                      where bc.id = p_lease_id and bc.contract_id = p_lease_id and bc.origin = 'workspace_contract'
                        and bc.workspace_id = p_workspace_id) then
    raise exception 'unknown lease';
  end if;

  with page as (
    select o.id, o.due_on, o.amount_cents, t.id as term_id,
           coalesce(t.kind, 'rent') as term_kind, coalesce(t.label, sc.title) as term_label
      from public.expense_occurrences o
      join public.expense_schedules sc on sc.id = o.schedule_id
      left join public.lease_terms t on t.schedule_id = o.schedule_id
     where sc.origin = 'workspace_contract' and sc.contract_id = p_lease_id
       and o.workspace_id = p_workspace_id and o.status <> 'rejected'
       and (p_before is null or o.due_on < p_before)
     order by o.due_on desc, o.id
     limit v_limit + 1
  ), shown as (
    select * from page order by due_on desc, id limit v_limit
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', s.id, 'due_on', s.due_on, 'expected_cents', s.amount_cents,
      'term_id', s.term_id, 'term_kind', s.term_kind, 'term_label', s.term_label,
      'matched_cents', coalesce((select sum(x.allocated_cents) from public.purchase_commitment_matches x
                                  where x.occurrence_id = s.id), 0),
      'matches', coalesce((select jsonb_agg(jsonb_build_object(
          'id', x.id, 'kind', x.kind, 'reason', x.reason,
          'purchase_id', x.purchase_id, 'line_id', x.purchase_line_id, 'line_no', pl.line_no,
          'reference', d.original_reference, 'allocated_cents', x.allocated_cents,
          'line_gross_cents', pl.gross_cents,
          'line_unallocated_cents', pl.gross_cents - coalesce((select sum(y.allocated_cents)
              from public.purchase_commitment_matches y where y.purchase_line_id = pl.id), 0),
          'reversed', exists (select 1 from public.purchase_commitment_matches r where r.original_match_id = x.id))
          order by x.created_datetime, x.id)
          from public.purchase_commitment_matches x
          join public.purchase_documents d on d.id = x.purchase_id
          join public.purchase_lines pl on pl.id = x.purchase_line_id
         where x.occurrence_id = s.id and x.kind in ('match', 'variance')), '[]'::jsonb))
      order by s.due_on desc, s.id), '[]'::jsonb),
    case when (select count(*) from page) > v_limit then (select min(due_on) from shown) end
    into v_rows, v_next
    from shown s;
  return jsonb_build_object('occurrences', v_rows, 'next_before', v_next);
end;
$function$
