-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_settled(o business_outbox, p_outcome text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_lets text := public.business_moved_lets(array[o.workspace_id]);
  v_state text := case
    when p_outcome in ('applied', 'duplicate', 'superseded') then 'delivered'
    -- a server that does not know this message yet, or will never take it: the owner tells that partner
    when p_outcome in ('malformed', 'unknown_method', 'bad_digest', 'event_conflict', 'unknown_kind', 'link_ended') then 'refused'
    else 'pending' end;
begin
  update public.business_outbox set state = v_state, outcome = p_outcome, lease_token = null, lease_until = null,
         settled_at = case when v_state <> 'pending' then now() end,
         next_attempt_at = case when v_state = 'pending' then now() + public.business_outbox_pause(attempts) else next_attempt_at end
   where event_id = o.event_id;
  if v_state = 'delivered' then perform public.remote_link_keys_go(array[o.link_id]); end if;
  perform set_config('deskilo.rest_lets', v_lets, true);
  return jsonb_build_object('state', v_state, 'outcome', p_outcome);
end
$function$
