-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_starred_messages()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return coalesce((
    select jsonb_agg(x order by x.starred_at desc) from (
      select s.message_kind, s.message_id, s.created_at as starred_at,
             src->>'body' as body, src->>'author_name' as author_name,
             src->>'sent_at' as sent_at, src->>'context_label' as context_label,
             src->>'context_kind' as context_kind, src->>'context_id' as context_id
        from public.message_stars s
        cross join lateral (select public.message_source(s.message_kind, s.message_id) as src) l
       where s.user_id = auth.uid() and l.src is not null
       order by s.created_at desc
       limit 200
    ) x), '[]'::jsonb);
end;
$function$
