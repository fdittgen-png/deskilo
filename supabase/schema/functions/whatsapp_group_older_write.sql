-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_older_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shown text := public.whatsapp_group_for_older_apps(new.id);
  v_sent text := btrim(new.whatsapp_group);
  v_group public.workspace_whatsapp_groups;
  -- the marked group is switched off or not for everybody
  v_hidden boolean;
begin
  -- the column follows its group, or is sent back as it was shown (also the empty one of a group that is not for everybody)
  if v_sent = v_shown then
    new.whatsapp_group := v_shown;
    return new;
  end if;
  select * into v_group from public.workspace_whatsapp_groups g where g.workspace_id = new.id and g.older_apps for update;
  v_hidden := v_group.id is not null and not (v_group.in_use and v_group.audience = 'everybody');
  new.whatsapp_group := v_shown;
  if v_sent <> '' then
    if v_group.link = v_sent or (v_hidden and public.whatsapp_link_code(v_group.link) = public.whatsapp_link_code(v_sent)) then
      return new;
    end if;
    -- a page that was opened before the link was replaced or its group deleted; a page as fresh as the row means what it sends
    if coalesce(current_setting('deskilo.whatsapp_page', true), '') <> 'fresh' and (v_group.id is null or v_group.link <> '' or v_hidden)
       and exists (select 1 from public.workspace_whatsapp_links_replaced r
                    where r.workspace_id = new.id and r.code = public.whatsapp_link_code(v_sent)) then
      return new;
    end if;
    -- the field stood empty: who fills it means a group everybody sees, and this one is not
    if v_hidden then
      raise exception 'the WhatsApp group of this field is switched off or not for everybody' using errcode = 'DKX02', detail = 'whatsapp_group_not_shown';
    end if;
    if not public.whatsapp_link_ok(v_sent) then
      raise exception 'this is not an invitation into a WhatsApp group' using errcode = 'DKX02', detail = 'whatsapp_link_malformed';
    end if;
  end if;
  perform set_config('deskilo.whatsapp_older_write', 'on', true);
  if v_group.id is null then
    -- a business without the marked group: the link an older app enters makes it, under the name of the business
    insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
    values (new.id, coalesce(nullif(left(btrim(new.name), 80), ''), 'WhatsApp'), v_sent, true);
  else
    update public.workspace_whatsapp_groups g
       set link = v_sent, value_changes = g.value_changes || jsonb_build_object('link', jsonb_build_object('at', now(), 'by', auth.uid()))
     where g.id = v_group.id;
  end if;
  perform set_config('deskilo.whatsapp_older_write', '', true);
  new.whatsapp_group := public.whatsapp_group_for_older_apps(new.id);
  return new;
end;
$function$
