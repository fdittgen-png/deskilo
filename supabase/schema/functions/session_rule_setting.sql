-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_rule_setting(p_workspace_id uuid, p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.setting_definitions;
  v jsonb;
  v_n numeric;
begin
  if p_key is null or p_key <> all (array['sessions.booking_opens_days', 'sessions.booking_closes_minutes',
      'sessions.cancel_deadline_hours', 'sessions.late_cancel_cost', 'sessions.no_show_cost', 'sessions.min_participants',
      'sessions.min_participants_check_hours', 'sessions.max_places_per_person', 'sessions.waiting_list',
      'sessions.waiting_promote_until_minutes', 'sessions.offer_hold_minutes', 'sessions.appointment_hold_minutes',
      'sessions.class_max_unpaid_purchases', 'sessions.class_rehold_cooldown_minutes',
      'sessions.guest_purchases', 'sessions.join_mode']) then
    return null; -- not a booking rule: never another setting's value
  end if;
  select * into d from public.setting_definitions where key = p_key;
  if not found then return null; end if;
  if p_workspace_id is not null and 'workspace' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.key = p_key and s.valid_to is null;
  end if;
  if v is null and 'platform' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'platform' and s.key = p_key and s.valid_to is null;
  end if;
  v := coalesce(v, d.default_value);
  if d.type in ('int', 'duration') then
    v_n := (v #>> '{}')::numeric;
    v_n := greatest(v_n, coalesce(d.floor_value, v_n), coalesce(d.min_value, v_n));
    v_n := least(v_n, coalesce(d.max_value, v_n));
    v := to_jsonb(v_n::bigint);
  end if;
  return v;
end;
$function$
