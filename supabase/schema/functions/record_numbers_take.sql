-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_numbers_take(p_workspace uuid, p_stays uuid, p_goes uuid, p_keys jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_numbers jsonb;
  v_into text := 'party';
begin
  select jsonb_object_agg(key, value) into v_numbers
    from jsonb_each_text(public.record_join_details(p_goes, false)) where p_keys ? key and value <> '';
  if v_numbers is null then return '{}'::jsonb; end if;
  update public.billing_parties
     set vat_id = coalesce(v_numbers ->> 'vat_id', vat_id), legal_id = coalesce(v_numbers ->> 'legal_id', legal_id), revision = revision + 1
   where member_id = p_stays;
  if not found then
    v_into := 'identity';
    insert into public.managed_identities (member_id, workspace_id, identity)
    select m.id, p_workspace, m.managed_identity || v_numbers from public.members m where m.id = p_stays
    on conflict (member_id) do update set identity = managed_identities.identity || v_numbers;
  end if;
  return (select jsonb_object_agg(key, jsonb_build_object('into', v_into, 'after', md5(value))) from jsonb_each_text(v_numbers));
end;
$function$
