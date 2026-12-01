-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_reimbursements_summary_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances')
                     or public.has_permission(p_workspace_id, 'managePurchases'), false)
     or public.feature_effective(p_workspace_id, 'purchases') is not true then
    raise exception using errcode = '42501', message = 'member reimbursements are not available';
  end if;
  with claims as materialized (
    select o.currency, o.state,
           (public.purchase_obligation_json(o)->>'remaining_cents')::bigint as remaining
      from public.purchase_obligations o
     where o.workspace_id = p_workspace_id and o.creditor_kind = 'member'
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'currency', currency, 'remaining_cents', remaining_cents,
           'held_cents', held_cents, 'obligations', n) order by currency), '[]'::jsonb)
    into v_rows
    from (select currency, sum(remaining) as remaining_cents,
                 coalesce(sum(remaining) filter (where state = 'held'), 0) as held_cents,
                 count(*) filter (where remaining > 0) as n
            from claims group by currency) t;
  return jsonb_build_object('workspace_id', p_workspace_id, 'rows', v_rows);
end;
$function$
