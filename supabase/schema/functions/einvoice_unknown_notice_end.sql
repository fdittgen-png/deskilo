-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_unknown_notice_end(p_transmission uuid, p_phase text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', p_phase, 'ended_at', now())
   where e.type = 'einvoice_outcome_unknown'
     and e.payload ->> 'transmission' = p_transmission::text
     and not (e.payload ? 'ended');
end;
$function$
