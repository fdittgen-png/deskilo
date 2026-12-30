-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_payables_page_v2(p_workspace_id uuid, p_list text DEFAULT 'open'::text, p_creditor_kind text DEFAULT NULL::text, p_supplier_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_after_day date DEFAULT NULL::date, p_after_created timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_wide boolean;
  v_me uuid;
  v_paid boolean := p_list = 'paid';
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_rows jsonb;
  v_next jsonb;
  v_totals jsonb;
begin
  if p_list is null or p_list not in ('open', 'paid') then
    raise exception 'unknown list' using errcode = 'DKN02', detail = 'list';
  end if;
  if p_creditor_kind is not null and p_creditor_kind not in ('member', 'supplier') then
    raise exception 'unknown creditor kind' using errcode = 'DKN02', detail = 'creditor_kind';
  end if;
  if (p_after_created is null) <> (p_after_id is null) or (p_after_day is not null and p_after_id is null) then
    raise exception 'a cursor names its moment and its id' using errcode = 'DKN02', detail = 'cursor';
  end if;
  v_wide := public.has_permission(p_workspace_id, 'viewFinances')
         or public.has_permission(p_workspace_id, 'managePurchases');
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_wide is not true and v_me is null then
    raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace';
  end if;
  with owed as materialized (
    select o.id, o.creditor_kind, o.currency, o.state, s.left_cents,
           o.created_datetime as c, -- real time: the order among equal days and the mark of a page, never shown
           case when v_paid then s.settled_on else o.due_on end as day
      from public.purchase_obligations o
      cross join lateral public.purchase_obligation_standing(o) s
     where o.workspace_id = p_workspace_id
       and (v_wide or o.creditor_member_id = v_me)
       and (p_creditor_kind is null or o.creditor_kind = p_creditor_kind)
       and (p_supplier_id is null or o.creditor_supplier_id = p_supplier_id)
       and o.state <> 'cancelled'
       and (s.left_cents is not distinct from 0) = v_paid
  ), page as (
    select w.*, row_number() over (order by
             case when not v_paid then w.day end asc nulls last, case when v_paid then w.day end desc nulls last,
             case when not v_paid then w.c end asc, case when v_paid then w.c end desc,
             case when not v_paid then w.id end asc, case when v_paid then w.id end desc) as rn
      from owed w
     where p_after_id is null
        or (p_after_day is not null and w.day is null)
        or (w.day is not distinct from p_after_day and case when v_paid then (w.c, w.id) < (p_after_created, p_after_id) else (w.c, w.id) > (p_after_created, p_after_id) end)
        or (case when v_paid then w.day < p_after_day else w.day > p_after_day end)
  ), shown as (
    select g.rn, g.day, g.c, g.id, jsonb_build_object(
             'obligation', public.purchase_obligation_json(o),
             'paid_on', case when v_paid then g.day end,
             'purchase', jsonb_build_object(
               'kind', d.kind, 'state', d.state, 'category', d.category,
               'original_reference', d.original_reference, 'received_on', d.received_on,
               'legacy', d.legacy_qualification <> 'none')) as j
      from page g
      join public.purchase_obligations o on o.id = g.id
      join public.purchase_documents d on d.workspace_id = o.workspace_id and d.id = o.purchase_id
     where g.rn <= v_limit
  )
  select coalesce((select jsonb_agg(j order by rn) from shown), '[]'::jsonb),
         (select jsonb_build_object('day', s.day, 'created', s.c, 'id', s.id) from shown s
           where s.rn = v_limit and exists (select 1 from page g where g.rn > v_limit)),
         case when not v_paid then coalesce((
           select jsonb_agg(jsonb_build_object('creditor_kind', t.creditor_kind, 'currency', t.currency, 'count', t.n,
                    'remaining_cents', t.remaining, 'held_cents', t.held) order by t.creditor_kind collate "C", t.currency collate "C")
             -- a sum with an unknown part is unknown, not the sum of the rest
             from (select w.creditor_kind, w.currency, count(*) as n,
                          case when count(*) = count(w.left_cents) then sum(w.left_cents) end as remaining,
                          case when count(*) = count(w.left_cents) then coalesce(sum(w.left_cents) filter (where w.state = 'held'), 0) end as held
                     from owed w group by w.creditor_kind, w.currency) t), '[]'::jsonb) end
    into v_rows, v_next, v_totals;
  return jsonb_build_object('rows', v_rows, 'next', v_next, 'totals', v_totals);
end;
$function$
