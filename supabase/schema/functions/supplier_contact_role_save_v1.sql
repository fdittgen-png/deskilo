-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_role_save_v1(p_workspace_id uuid, p_request_id uuid, p_role jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contact_roles;
  v_label text;
  v_order int;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_role is null or jsonb_typeof(p_role) <> 'object' then
    raise exception 'a contact role is an object' using errcode = 'DKX02', detail = 'role_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_role::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_role_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_role ->> 'id', '') is not null then
    select * into v_row from public.supplier_contact_roles where id = (p_role ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown contact role' using errcode = 'DKX02', detail = 'role_unknown';
    end if;
  end if;
  v_label := case when p_role ? 'label' then btrim(coalesce(p_role ->> 'label', '')) else coalesce(v_row.label, '') end;
  v_order := coalesce((p_role ->> 'sort_order')::int, v_row.sort_order, 1000);
  if char_length(v_label) > 60 then
    raise exception 'the name of a contact role is at most 60 characters' using errcode = 'DKX02', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'a contact role has a name' using errcode = 'DKX02', detail = 'label_required';
  end if;
  if v_label <> '' and exists (
       select 1 from public.supplier_contact_roles r
        where r.workspace_id = p_workspace_id and r.retired_at is null and lower(btrim(r.label)) = lower(v_label)
          and r.id is distinct from v_row.id) then
    raise exception 'another active contact role has this name' using errcode = 'DKX02', detail = 'label_taken';
  end if;
  if v_row.id is null then
    insert into public.supplier_contact_roles (workspace_id, code, label, sort_order)
    values (p_workspace_id, 'r_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order)
    returning * into v_row;
  else
    update public.supplier_contact_roles set label = v_label, sort_order = v_order where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'label', v_row.label, 'sort_order', v_row.sort_order,
                              'built_in', v_row.built_in, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_role_save', v_digest, v_out);
end;
$function$
