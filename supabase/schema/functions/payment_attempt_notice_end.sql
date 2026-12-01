-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_attempt_notice_end(p_intent uuid, p_how text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_how not in ('read', 'settled', 'ended') then
    raise exception 'unknown end of a notice: %', p_how using errcode = '22023';
  end if;
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', p_how, 'ended_at', now())
   where e.workspace_id = (select i.workspace_id from public.payment_intents i where i.id = p_intent)
     and e.type = 'payment_attempt_unreadable'
     and e.payload ->> 'intent' = p_intent::text
     and (not (e.payload ? 'ended')
          or (p_how = 'settled' and e.payload ->> 'ended' = 'ended'));
end;
$function$
