-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_in_force(p_order_id uuid)
 RETURNS customer_order_revisions
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rev public.customer_order_revisions;
begin
  if exists (select 1 from public.customer_order_revisions r where r.order_id = p_order_id and r.status = 'draft') then
    raise exception 'an amendment is open: confirm or discard it first' using errcode = 'DKQ03';
  end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = p_order_id and r.status = 'confirmed' and r.superseded_at is null;
  return v_rev;
end
$function$
