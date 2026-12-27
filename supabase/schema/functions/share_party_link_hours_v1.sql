-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.share_party_link_hours_v1(p_link_id uuid, p_share boolean, p_from date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.party_links;
  v_me uuid;
  v_from date;
  v_changed boolean;
begin
  if public.mcp_is_delegated() then
    raise exception 'only someone who manages the teachers shares their hours' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id for update;
  if l.id is null or l.subject_kind <> 'teacher' or l.state <> 'confirmed'
     or not public.has_permission(l.workspace_id, 'manageServices') then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if p_share is null then
    raise exception 'a grant shares or withdraws' using errcode = 'DKU07';
  end if;
  if p_share then
    -- without a day a share that stands keeps the one it has: an app that knows none changes nothing by asking again
    v_from := coalesce(p_from, public.party_link_hours_from(l), public.workspace_today(l.workspace_id));
    if not isfinite(v_from) or v_from > public.workspace_today(l.workspace_id) then
      raise exception 'hours are shared from today or an earlier day' using errcode = 'DKU07';
    end if;
  end if;
  v_changed := v_from is distinct from public.party_link_hours_from(l);
  if v_changed then
    select m.id into v_me from public.members m
     where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.party_links
       set hours_shared_at = case when p_share then now() end, hours_shared_by = case when p_share then v_me end, hours_shared_from = v_from
     where id = l.id;
  end if;
  return jsonb_build_object('link_id', l.id, 'hours_shared', p_share, 'hours_shared_from', v_from, 'changed', v_changed);
end;
$function$
