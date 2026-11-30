-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_holds(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'viewFinances')
             or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'only someone who reads this workspace''s finances reads its holds'
      using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(public.retention_holds_json(h)
                                    order by h.released_at is not null, h.placed_at desc)
                     from public.retention_holds h where h.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
