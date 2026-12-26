-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decline_event_v1(p_event_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_words text := btrim(coalesce(p_reason, ''), E' \t\r\n');
begin
  if v_words = '' then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'a decline says why');
  elsif char_length(v_words) > 500 then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "too_long", "most": 500}'::jsonb, 'at most 500 characters');
  end if;
  perform public.respond_to_event(p_event_id, false);
  update public.event_decisions d set reason = v_words
    from public.members m
   where d.event_id = p_event_id and m.id = d.member_id and m.user_id = auth.uid() and d.decision = 'reject';
end;
$function$
