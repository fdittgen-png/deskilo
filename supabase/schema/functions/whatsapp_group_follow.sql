-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid := coalesce(new.workspace_id, old.workspace_id);
begin
  -- the business itself is being deleted
  if not exists (select 1 from public.workspaces w where w.id = v_workspace) then
    return null;
  end if;
  if tg_op <> 'INSERT' then
    if old.older_apps and old.link <> ''
       and (tg_op = 'DELETE' or not new.older_apps or public.whatsapp_link_code(new.link) <> public.whatsapp_link_code(old.link)) then
      insert into public.workspace_whatsapp_links_replaced (workspace_id, code) values (v_workspace, public.whatsapp_link_code(old.link))
      on conflict (workspace_id, code) do nothing;
    end if;
    if tg_op = 'DELETE' or new.link <> old.link then
      update public.events e set payload = e.payload || jsonb_build_object('ended', 'link_replaced', 'ended_at', now())
       where e.workspace_id = v_workspace and e.type = 'whatsapp_link_broken' and e.payload ->> 'group' = old.id::text and not (e.payload ? 'ended');
    end if;
  end if;
  if tg_op <> 'DELETE' and new.older_apps and new.link <> '' then
    delete from public.workspace_whatsapp_links_replaced r where r.workspace_id = v_workspace and r.code = public.whatsapp_link_code(new.link);
  end if;
  -- an older app is writing the row of the business right now: that write puts the column right itself
  if coalesce(current_setting('deskilo.whatsapp_older_write', true), '') <> 'on' then
    update public.workspaces w set whatsapp_group = public.whatsapp_group_for_older_apps(v_workspace)
     where w.id = v_workspace and w.whatsapp_group is distinct from public.whatsapp_group_for_older_apps(v_workspace);
  end if;
  return null;
end;
$function$
