-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_share_v1(p_kind text, p_conversation uuid, p_on boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_pair record;
  v_ended timestamptz;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if p_on is null then
    raise exception 'on or off' using errcode = 'DKN02', detail = 'on';
  end if;
  if not p_on then
    delete from public.account_whatsapp_shares where owner_id = v_me and shared_with = v_pair.other_user;
    return false;
  end if;
  if not exists (select 1 from public.profiles p where p.id = v_me and btrim(coalesce(p.whatsapp, '')) <> '') then
    raise exception 'whatsapp number missing' using errcode = 'DKN03', detail = 'whatsapp_number_missing';
  end if;
  perform public.whatsapp_pair_lock(v_me, v_pair.other_user);
  if not v_pair.is_two or v_pair.other_user is null or v_pair.request_state <> 'accepted'
     or (v_pair.workspace_id is not null and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration'))
     or exists (select 1 from public.account_blocks b where b.blocker = v_me and b.blocked = v_pair.other_user) then
    raise exception 'whatsapp unavailable' using errcode = 'DKN03', detail = 'whatsapp_unavailable';
  end if;
  if public.account_blocked_between(v_me, v_pair.other_user) then v_ended := now(); end if;
  insert into public.account_whatsapp_shares (owner_id, shared_with, ended_at) values (v_me, v_pair.other_user, v_ended)
  on conflict (owner_id, shared_with) do update set ended_at = excluded.ended_at;
  return true;
end;
$function$
