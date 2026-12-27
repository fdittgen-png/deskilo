-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_party_link_v1(p_supplier_id uuid, p_financial_subject_id uuid, p_expected_person_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_supplier public.suppliers;
  v_person uuid;
  v_actor uuid;
begin
  select * into v_supplier from public.suppliers where id = p_supplier_id for update;
  if v_supplier.id is null then
    raise exception 'no such supplier' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'supplier')::text;
  end if;
  perform public.supplier_party_link_allowed(v_supplier.workspace_id);
  -- a present subject only: a member who left keeps their person (members.person_id never changes), so the link
  -- must not reach them, unless they are still here as a customer
  select public.directory_person_canonical(m.person_id) into v_person from public.members m
   where m.id = p_financial_subject_id and m.workspace_id = v_supplier.workspace_id
     and (m.status in ('active', 'paused', 'pending', 'customer') or public.former_member_is_customer(m));
  if v_person is null then
    raise exception 'no such member here' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'subject')::text;
  end if;
  if public.directory_person_canonical(v_supplier.person_id) is not distinct from v_person then
    return jsonb_build_object('changed', false, 'person_id', v_supplier.person_id);
  end if;
  if v_supplier.person_id is distinct from p_expected_person_id then
    raise exception 'the supplier''s link changed meanwhile' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'changed')::text;
  end if;
  perform set_config('deskilo.party_link', 'on', true);
  update public.suppliers set person_id = v_person where id = v_supplier.id;
  perform set_config('deskilo.party_link', '', true);
  select m.id into v_actor from public.members m
   where m.workspace_id = v_supplier.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_supplier.workspace_id, 'supplier_party_link', 'modified', v_actor, p_financial_subject_id,
          jsonb_build_object('supplier', v_supplier.id, 'linked', true), 'applied');
  return jsonb_build_object('changed', true, 'person_id', v_person);
end;
$function$
