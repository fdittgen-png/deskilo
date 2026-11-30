-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_share_at_once(p_member_id uuid, p_pct integer, p_actor uuid, p_event uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
  v_today date;
  v_on date;
  v_id uuid;
begin
  select * into v_m from public.members where id = p_member_id;
  perform pg_advisory_xact_lock(hashtext(v_m.workspace_id::text));
  v_today := public.workspace_today(v_m.workspace_id);
  v_on := public.member_first_open_period(p_member_id, v_today);
  if v_on = date_trunc('month', v_today)::date then
    update public.members set subscription_pct = p_pct where id = p_member_id;
    return jsonb_build_object('effective_on', v_on, 'state', 'applied');
  end if;
  insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state,
    source, requested_by, event_id)
  values (v_m.workspace_id, p_member_id, 'share', p_pct, v_on, 'scheduled', 'immediate',
    p_actor, p_event) returning id into v_id;
  return jsonb_build_object('effective_on', v_on, 'state', 'scheduled', 'change_id', v_id);
end;
$function$
