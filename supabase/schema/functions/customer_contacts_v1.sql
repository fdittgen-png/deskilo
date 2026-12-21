-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contacts_v1(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  return coalesce((
    select jsonb_agg(public.customer_contact_json(c)
                     order by c.retired_at is not null, not c.preferred, lower(c.name), c.id)
      from public.customer_contacts c
     where c.workspace_id = p_workspace_id and c.member_id = p_subject), '[]'::jsonb);
end;
$function$
