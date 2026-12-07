-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_party_unlink_v1(p_supplier_id uuid, p_expected_person_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_supplier public.suppliers;
  v_actor uuid;
begin
  select * into v_supplier from public.suppliers where id = p_supplier_id for update;
  if v_supplier.id is null then
    raise exception 'no such supplier' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'supplier')::text;
  end if;
  perform public.supplier_party_link_allowed(v_supplier.workspace_id);
  if v_supplier.person_id is null then
    return jsonb_build_object('changed', false);
  end if;
  if v_supplier.person_id is distinct from p_expected_person_id then
    raise exception 'the supplier''s link changed meanwhile' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'changed')::text;
  end if;
  perform set_config('deskilo.party_link', 'on', true);
  update public.suppliers set person_id = null where id = v_supplier.id;
  perform set_config('deskilo.party_link', '', true);
  select m.id into v_actor from public.members m
   where m.workspace_id = v_supplier.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_supplier.workspace_id, 'supplier_party_link', 'modified', v_actor, v_actor,
          jsonb_build_object('supplier', v_supplier.id, 'linked', false), 'applied');
  return jsonb_build_object('changed', true);
end;
$function$
