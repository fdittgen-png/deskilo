-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_bring_customer(p_row take_on_rows, p_member uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w constant uuid := p_row.workspace_id;
  v_capacity text := nullif(btrim(p_row.data ->> 'capacity'), '');
begin
  -- the writer keeps a field nobody sends, so every column is sent
  perform public.billing_party_save_v1(w, p_member,
    (select jsonb_object_agg(c, coalesce(p_row.data ->> c, '')) from unnest(public.take_on_columns_v1('customers')) c
      where c not in ('key', 'capacity')), null, v_capacity);
  if v_capacity is null and exists (select 1 from public.members where id = p_member and customer_capacity is not null) then
    perform public.set_member_customer_capacity(p_member, null);
  end if;
  perform public.billing_customer_archive_v1(w, p_member, false,
    (select p.revision from public.billing_parties p where p.member_id = p_member));
  return p_member;
end;
$function$
