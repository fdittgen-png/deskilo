-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refresh_public_workspace_card(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if public.feature_effective(p_workspace, 'publicListings')
    and exists (select 1 from public.workspaces w
                 where w.id = p_workspace
                   and (w.visibility_set_at is not null
                        or exists (select 1 from public.workspace_public_pages p
                                    where p.workspace_id = w.id and p.published))) then
  insert into public.public_workspace_cards(workspace_id, name, search_text, document)
   select w.id, w.name,
          public.public_card_search_text(w.name || ' ' || coalesce(card ->> 'address', '')
            || coalesce(' ' || (select string_agg(concat_ws(' ', sv ->> 'name', sv ->> 'category'), ' ')
                                  from jsonb_array_elements(coalesce(card -> 'services', '[]'::jsonb)) sv), '')),
          card
     from public.workspaces w
     cross join lateral (select public.public_workspace_document(w.id) as doc) d
     cross join lateral (
       select case when w.visibility = 'private'
                        and not exists (select 1 from public.workspace_public_pages p
                                         where p.workspace_id = w.id and p.published)
                   then jsonb_build_object('name', d.doc -> 'name', 'address', d.doc -> 'address',
                                           'host_type', d.doc -> 'host_type')
                   else d.doc end || case when w.environment = 'dev' then '{"test": true}'::jsonb else '{}'::jsonb end as card) c
    where w.id = p_workspace
   on conflict (workspace_id) do update
     set name = excluded.name, search_text = excluded.search_text,
         document = excluded.document, updated_at = now();
 else delete from public.public_workspace_cards where workspace_id = p_workspace; end if;
end;
$function$
