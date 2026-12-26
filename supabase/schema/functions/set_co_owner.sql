-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_co_owner(p_member_id uuid, p_status text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_subject public.members;
begin
  if p_status not in ('none', 'active', 'passive') then
    raise exception 'unknown co-owner status';
  end if;
  select * into v_subject from public.members where id = p_member_id;
  if v_subject.id is null then raise exception 'unknown member'; end if;
  if not public.is_owner_of(v_subject.workspace_id) then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if p_status <> 'none' then
    perform public.require_feature(v_subject.workspace_id, 'coOwner');
  end if;
  if v_subject.is_owner then
    raise exception 'owners need no co-owner status';
  end if;
  if v_subject.is_kiosk then raise exception 'a kiosk cannot co-own'; end if;
  if v_subject.status <> 'active' then
    raise exception 'not an active member';
  end if;
  update public.members
    set co_owner = p_status,
        -- Owner permissions NOW: the active flavor also joins the admin
        -- surfaces its new rights operate through.
        is_admin = case when p_status = 'active' then true else is_admin end
    where id = p_member_id;
end;
$function$
