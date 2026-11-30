-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_directory_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.network_id is not null then
    -- what waits to be sent says the old value: it is withdrawn and asserted again
    update public.membership_fact_outbox set state = 'expired'
     where network_id = new.network_id and state = 'pending' and status <> 'tombstone';
    update public.membership_fact_state set last_asserted_at = null
     where network_id = new.network_id and status <> 'tombstone';
  end if;
  return null;
end;
$function$
