-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_hmrc_submission(p_declaration_id uuid, p_holder text, p_sent boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_sent then
    update public.hmrc_submissions set state = 'unconfirmed'
     where declaration_id = p_declaration_id and holder = p_holder and state = 'in_flight';
  else
    delete from public.hmrc_submissions
     where declaration_id = p_declaration_id and holder = p_holder and state = 'in_flight';
  end if;
end;
$function$
