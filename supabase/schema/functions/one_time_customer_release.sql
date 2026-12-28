-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.one_time_customer_release(p_workspace uuid, p_member uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ref record;
  v_used boolean;
begin
  if not exists (select 1 from public.members m
                  where m.id = p_member and m.workspace_id = p_workspace and m.status = 'customer' and m.one_time) then
    return false;
  end if;
  for v_ref in
    select c.conrelid::regclass as tbl, a.attname as col
      from pg_constraint c
     cross join lateral unnest(c.conkey, c.confkey) k(own, ref)
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.own
      join pg_attribute r on r.attrelid = c.confrelid and r.attnum = k.ref
     where c.contype = 'f' and c.confrelid = 'public.members'::regclass and r.attname = 'id'
       -- the party, the addresses and the VAT numbers are the customer's own and go with it
       and c.conrelid not in ('public.billing_parties'::regclass, 'public.customer_addresses'::regclass, 'public.customer_vat_numbers'::regclass)
  loop
    execute format('select exists (select 1 from %s where %I = $1)', v_ref.tbl, v_ref.col) into v_used using p_member;
    if v_used then return false; end if;
  end loop;
  perform public.customer_addresses_erase(p_workspace, p_member);
  perform public.customer_vat_numbers_erase(p_workspace, p_member);
  perform public.take_on_values_erase(p_workspace, p_member);
  delete from public.billing_parties where member_id = p_member;
  delete from public.members where id = p_member;
  return true;
end;
$function$
