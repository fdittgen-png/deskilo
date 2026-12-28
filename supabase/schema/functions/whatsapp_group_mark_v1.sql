-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_mark_v1(p_workspace_id uuid, p_group_id uuid, p_request_id uuid, p_mark text, p_on boolean, p_link_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- so many people have to say that a link does not work before those who manage the groups are told
  c_reports constant int := 3;
  v_group public.workspace_whatsapp_groups;
  v_me public.members;
  v_mark public.workspace_whatsapp_group_marks;
  v_owner uuid;
  v_counted boolean := true;
  v_digest text;
  v_done jsonb;
begin
  -- the business before its group, as the saves do; the group is held so that the third report sees the two others
  perform 1 from public.workspaces w where w.id = p_workspace_id for key share;
  perform 1 from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id and g.id = p_group_id for update;
  perform public.whatsapp_group_open_v1(p_workspace_id, p_group_id);
  if p_on is null or coalesce(p_mark, '') not in ('joined', 'broken') or (p_mark = 'broken' and p_on and p_link_version is null) then
    raise exception 'a mark says joined or broken, and of which link' using errcode = 'DKX02', detail = 'mark_malformed';
  end if;
  v_digest := md5(concat_ws('|', p_group_id, p_mark, p_on, p_link_version));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'whatsapp_group_mark', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  select * into v_group from public.workspace_whatsapp_groups g where g.id = p_group_id;
  v_me := public.my_active_member(p_workspace_id);
  if p_mark = 'broken' and p_on and p_link_version <> v_group.link_version then
    v_counted := false;
  else
    insert into public.workspace_whatsapp_group_marks as k (workspace_id, group_id, member_id, joined_at, broken_version)
    values (p_workspace_id, p_group_id, v_me.id, case when p_mark = 'joined' and p_on then now() end,
            case when p_mark = 'broken' and p_on then v_group.link_version end)
    on conflict (group_id, member_id) do update
      set joined_at = case when p_mark <> 'joined' then k.joined_at when p_on then coalesce(k.joined_at, now()) end,
          broken_version = case when p_mark <> 'broken' then k.broken_version else excluded.broken_version end;
  end if;
  if p_mark = 'broken' and p_on and v_counted
     and (v_me.is_owner or v_me.is_admin or v_me.co_owner = 'active'
          or (select count(*) from public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.status = 'active'
               where k.group_id = p_group_id and k.broken_version = v_group.link_version) >= c_reports) then
    -- in the name of the business: who reported a link is told to nobody
    select m.id into v_owner from public.members m
     where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active' order by m.joined_at, m.id limit 1;
    if v_owner is not null then
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (p_workspace_id, 'whatsapp_link_broken', 'created', v_owner, v_owner, jsonb_build_object('group', p_group_id, 'name', v_group.name), 'applied')
      on conflict ((payload ->> 'group')) where type = 'whatsapp_link_broken' and not (payload ? 'ended') do nothing;
    end if;
  end if;
  select * into v_mark from public.workspace_whatsapp_group_marks k where k.group_id = p_group_id and k.member_id = v_me.id;
  return public.request_finish(p_workspace_id, p_request_id, 'whatsapp_group_mark', v_digest, jsonb_build_object('id', p_group_id,
    'joined', v_mark.joined_at is not null, 'broken', coalesce(v_mark.broken_version = v_group.link_version, false), 'counted', v_counted,
    'link_version', v_group.link_version));
end;
$function$
