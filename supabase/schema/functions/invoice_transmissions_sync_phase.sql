-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_transmissions_sync_phase()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.phase is null or (tg_op = 'INSERT' and new.business_key is null)
  then
    -- an older Edge Function writes `status` only (no business key)
    new.phase := new.status;
  elsif tg_op = 'UPDATE' and new.business_key is null
      and new.status is distinct from old.status then
    -- a deployed older Edge Function's status action writes `status`
    -- on a legacy row: the phase follows it
    new.phase := new.status;
  end if;
  new.status := case new.phase
    when 'accepted' then 'accepted'
    when 'rejected' then 'rejected'
    else 'failed' end;
  if new.phase in ('prepared', 'sent', 'uncertain') and new.detail = '' then
    new.detail := 'In progress or unresolved - do not resend';
  end if;
  return new;
end;
$function$
