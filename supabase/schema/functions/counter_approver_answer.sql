-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_approver_answer(p_workspace_id uuid, p_approver_member_id uuid, p_permission text, p_pin text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_approver public.members;
  v_pin_hash text;
  v_ok boolean;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_recent int;
  v_hour int;
  v_day int;
begin
  select * into v_approver from public.members m
   where m.id = p_approver_member_id and m.workspace_id = p_workspace_id and m.status = 'active';
  if v_approver.id is null or not public.member_has_permission(v_approver.id, p_permission) then
    return 'not_allowed';
  end if;
  -- one bcrypt operation for every attempt, a PIN set or not; the dummy is not a credential and matches nothing
  select k.pin_hash into v_pin_hash from public.account_badge_pins k where k.user_id = v_approver.user_id;
  v_ok := coalesce(extensions.crypt(coalesce(p_pin, ''), coalesce(nullif(v_pin_hash, ''),
    '$2a$10$2plMicy7EHI.UoIbbvMoN.1Qo8HHEaVimd3U1x43GzYgUfyETw.H.')) = v_pin_hash, false);
  -- the wrong PINs of this person, for every kind of approval and in every business, lock their approvals as a badge's
  -- lock it: the window, twice as many in an hour, three times as many in a day
  perform pg_advisory_xact_lock(hashtextextended('counter-discount-pin:' || v_approver.user_id::text, 0));
  select count(*) filter (where a.decided_at > now() - make_interval(mins => v_window)),
         count(*) filter (where a.decided_at > now() - make_interval(hours => 1)), count(*)
    into v_recent, v_hour, v_day
    from (select d.approver_member_id, d.decided_at from public.counter_discount_approvals d where d.outcome = 'wrong_pin'
          union all
          select s.approver_member_id, s.decided_at from public.counter_second_person_approvals s where s.outcome = 'wrong_pin') a
    join public.members m on m.id = a.approver_member_id
   where m.user_id = v_approver.user_id and a.decided_at > now() - make_interval(days => 1);
  if v_recent >= v_failures or v_hour >= 2 * v_failures or v_day >= 3 * v_failures then
    return 'locked';
  end if;
  return case when v_ok then 'approved' else 'wrong_pin' end;
end;
$function$
