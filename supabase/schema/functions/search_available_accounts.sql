-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.search_available_accounts(p_query text, p_before uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_query is null or length(btrim(p_query)) not between 2 and 100 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x) from (
    select p.id, p.display_name as name
      from public.profiles p
     where p.id <> auth.uid()
       and position(public.fold_for_search(btrim(p_query)) in public.fold_for_search(p.display_name)) > 0
       and (p_before is null or p.id > p_before)
       and public.account_field_visible_to(p.id, 'reachability', auth.uid())
     order by p.id limit 50) x), '[]'::jsonb);
end;
$function$
