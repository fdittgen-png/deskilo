-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_wording_check(p_workspace_id uuid, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_texts jsonb := '{}'::jsonb;
  v_lang text;
  v_text text;
  v_needle text;
  v_needles text[];
begin
  select * into w from public.workspaces where id = p_workspace_id;
  if coalesce(p_config->'workspace'->>'invitation_template', '') <> '' then
    v_texts := jsonb_build_object('default', p_config->'workspace'->>'invitation_template');
  end if;
  if jsonb_typeof(p_config->'workspace'->'invitation_templates') = 'object' then
    v_texts := v_texts || (p_config->'workspace'->'invitation_templates');
  end if;
  if v_texts = '{}'::jsonb then
    return;
  end if;
  v_needles := array(
    select distinct lower(trim(n)) from unnest(array[
      w.name, w.street, w.city, w.postal_code, w.address, w.legal_id, w.vat_id,
      w.whatsapp_group, w.invite_code]) n
     where char_length(trim(coalesce(n, ''))) >= 3
    union
    select lower(k) from public.whatsapp_link_words(p_workspace_id) k
    union
    select distinct lower(trim(v)) from public.members m
      left join public.profiles p on p.id = m.user_id
      left join auth.users u on u.id = m.user_id,
      lateral unnest(array[m.managed_name, p.display_name, u.email::text]) v
     where m.workspace_id = p_workspace_id and char_length(trim(coalesce(v, ''))) >= 3);
  for v_lang, v_text in select key, value #>> '{}' from jsonb_each(v_texts) loop
    foreach v_needle in array v_needles loop
      if position(v_needle in lower(coalesce(v_text, ''))) > 0 then
        raise exception using errcode = 'P0001',
          message = format('the %s invitation text still names this space or its people; use placeholders such as {workspaceName} before publishing it', v_lang);
      end if;
    end loop;
  end loop;
end;
$function$
