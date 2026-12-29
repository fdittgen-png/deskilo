-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_confirm_v1(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_who uuid := auth.uid();
  v_tries integer; v_state text; v_said text; v_detail text;
begin
  -- nobody is a member here yet, so command_actor has nobody to look up
  if v_who is null or public.mcp_is_delegated() then perform public.refuse('DKN01', null, 'sign in first'); end if;
  -- one call of an account at a time, or many at once would be counted as one
  perform pg_advisory_xact_lock(hashtextextended('business_move_tries:' || v_who, 0));
  begin
    select t.tries into v_tries from public.business_move_tries t where t.user_id = v_who and t.since > now() - make_interval(hours => 1);
    if v_tries >= 10 then
      perform public.refuse('DKR32', jsonb_build_object('reason', 'tries'), 'too many wrong codes: wait an hour');
    end if;
    return public.business_move_confirm(p_code);
  exception when sqlstate 'DKR28' or sqlstate 'DKR29' or sqlstate 'DKR30' or sqlstate 'DKR31' or sqlstate 'DKR32' or sqlstate 'DKR35' or sqlstate 'DKR36' then
    get stacked diagnostics v_state = returned_sqlstate, v_said = message_text, v_detail = pg_exception_detail;
  end;
  if v_state = 'DKR29' then perform public.business_move_note_other(p_code); end if;
  if v_state = 'DKR28' then
    insert into public.business_move_tries as t (user_id, tries, since) values (v_who, 1, now())
    on conflict (user_id) do update set tries = case when t.since > now() - make_interval(hours => 1) then t.tries + 1 else 1 end,
                                        since = case when t.since > now() - make_interval(hours => 1) then t.since else now() end;
  end if;
  return v_detail::jsonb || jsonb_build_object('refused', v_state, 'said', v_said);
end
$function$
