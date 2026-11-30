-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.claim_accounting_refresh_lease(p_connection_id uuid, p_holder text, p_seconds integer)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_claimed uuid;
begin
  if char_length(btrim(coalesce(p_holder, ''))) not between 8 and 100 then
    raise exception 'a lease holder is 8 to 100 characters' using errcode = '22023';
  end if;
  update public.accounting_connections c
     set refresh_lease_holder = p_holder,
         refresh_lease_until = now() + make_interval(secs => least(greatest(coalesce(p_seconds, 30), 5), 60))
   where c.id = p_connection_id and c.revoked_at is null
     and (c.refresh_lease_until is null or c.refresh_lease_until < now()
          or c.refresh_lease_holder = p_holder)
  returning c.id into v_claimed;
  return v_claimed is not null;
end;
$function$
