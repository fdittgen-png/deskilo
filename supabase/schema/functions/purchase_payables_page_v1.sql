-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_payables_page_v1(p_workspace_id uuid, p_creditor_kind text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_after_created timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_wide boolean;
  v_me uuid;
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_rows jsonb;
  v_count int;
  v_last_c timestamptz;
  v_last_i uuid;
begin
  if p_creditor_kind is not null and p_creditor_kind not in ('member', 'supplier') then
    raise exception 'unknown creditor kind';
  end if;
  v_wide := public.has_permission(p_workspace_id, 'viewFinances')
         or public.has_permission(p_workspace_id, 'managePurchases');
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if not v_wide and v_me is null then
    raise exception 'unknown workspace';
  end if;
  with q as (
    select jsonb_build_object(
             'obligation', public.purchase_obligation_json(o),
             'purchase', jsonb_build_object(
               'kind', d.kind, 'state', d.state, 'category', d.category,
               'original_reference', d.original_reference, 'received_on', d.received_on,
               'legacy', d.legacy_qualification <> 'none')) as j,
           o.created_datetime as c, o.id as i,
           row_number() over (order by o.created_datetime desc, o.id desc) as rn
      from public.purchase_obligations o
      join public.purchase_documents d
        on d.workspace_id = o.workspace_id and d.id = o.purchase_id
     where o.workspace_id = p_workspace_id
       and (v_wide or o.creditor_member_id = v_me)
       and (p_creditor_kind is null or o.creditor_kind = p_creditor_kind)
       and (p_after_created is null
            or (o.created_datetime, o.id) < (p_after_created, p_after_id))
     order by o.created_datetime desc, o.id desc
     limit v_limit + 1)
  select coalesce(jsonb_agg(j order by rn) filter (where rn <= v_limit), '[]'::jsonb),
         count(*)::int,
         (array_agg(c order by rn) filter (where rn = v_limit))[1],
         (array_agg(i order by rn) filter (where rn = v_limit))[1]
    into v_rows, v_count, v_last_c, v_last_i
    from q;
  return jsonb_build_object(
    'rows', v_rows,
    'next', case when v_count > v_limit
                 then jsonb_build_object('created', v_last_c, 'id', v_last_i) end);
end;
$function$
