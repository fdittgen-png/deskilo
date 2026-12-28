-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_groups_order_v1(p_workspace_id uuid, p_group_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if (select coalesce(array_agg(g.id order by g.id), '{}') from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id)
     is distinct from (select coalesce(array_agg(x order by x), '{}') from unnest(p_group_ids) x) then
    raise exception 'the WhatsApp groups changed meanwhile' using errcode = 'DK409', detail = '{"reason": "changed_meanwhile"}';
  end if;
  update public.workspace_whatsapp_groups g set sort_order = o.place - 1
    from unnest(p_group_ids) with ordinality o(id, place) where g.id = o.id and g.workspace_id = p_workspace_id and g.sort_order <> o.place - 1;
end;
$function$
