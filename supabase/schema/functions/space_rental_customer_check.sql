-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_customer_check(p_workspace_id uuid, p_customer_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.billing_parties b
                  where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.archived_at is null) then
    raise exception 'the customer is archived or not a billing customer here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
end $function$
