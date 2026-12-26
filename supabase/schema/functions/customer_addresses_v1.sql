-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_addresses_v1(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  if not exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace_id and public.customer_record_kept(m)) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  return coalesce((
    select jsonb_agg(public.customer_address_json(a)
                     order by a.archived_at is not null, not a.default_for_delivery, lower(a.label), a.id)
      from public.customer_addresses a
     where a.workspace_id = p_workspace_id and a.member_id = p_subject), '[]'::jsonb);
end;
$function$
