-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_save_v1(p_workspace_id uuid, p_request_id uuid, p_contact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_supplier uuid;
  v_role uuid;
  v_name text;
  v_email text;
  v_phone text;
  v_note text;
  v_preferred boolean;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_contact is null or jsonb_typeof(p_contact) <> 'object' then
    raise exception 'a supplier contact is an object' using errcode = 'DKX02', detail = 'contact_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_contact::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_contact ->> 'id', '') is not null then
    select * into v_row from public.supplier_contacts where id = (p_contact ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
    end if;
    v_supplier := v_row.supplier_id;
  else
    v_supplier := nullif(p_contact ->> 'supplier_id', '')::uuid;
  end if;
  if v_supplier is null or not exists (select 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id) then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_name := case when p_contact ? 'name' then btrim(coalesce(p_contact ->> 'name', '')) else coalesce(v_row.name, '') end;
  v_email := case when p_contact ? 'email' then btrim(coalesce(p_contact ->> 'email', '')) else coalesce(v_row.email, '') end;
  v_phone := case when p_contact ? 'phone' then btrim(coalesce(p_contact ->> 'phone', '')) else coalesce(v_row.phone, '') end;
  v_note := case when p_contact ? 'note' then btrim(coalesce(p_contact ->> 'note', '')) else coalesce(v_row.note, '') end;
  v_preferred := case when p_contact ? 'preferred' then coalesce((p_contact ->> 'preferred')::boolean, false) else coalesce(v_row.preferred, false) end;
  v_role := case when p_contact ? 'role_id' then nullif(p_contact ->> 'role_id', '')::uuid else v_row.role_id end;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a contact has a name of 1-120 characters' using errcode = 'DKX02', detail = 'name_required';
  end if;
  if v_email <> '' and (v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$' or char_length(v_email) > 254) then
    raise exception 'the e-mail of a contact is an address' using errcode = 'DKX02', detail = 'email_invalid';
  end if;
  if char_length(v_phone) > 40 or char_length(v_note) > 300 then
    raise exception 'the phone or the note of a contact is too long' using errcode = 'DKX02', detail = 'too_long';
  end if;
  -- the role is an active role of the business, or the one the contact already holds
  if v_role is null or not exists (
       select 1 from public.supplier_contact_roles r
        where r.id = v_role and r.workspace_id = p_workspace_id and (r.retired_at is null or r.id is not distinct from v_row.role_id)) then
    raise exception 'unknown contact role' using errcode = 'DKX02', detail = 'role_unknown';
  end if;
  if v_preferred and v_email = '' then
    raise exception 'the preferred purchasing contact has an e-mail' using errcode = 'DKX02', detail = 'preferred_needs_email';
  end if;
  if v_preferred and v_row.retired_at is not null then
    raise exception 'a retired contact is not the preferred contact' using errcode = 'DKX02', detail = 'preferred_retired';
  end if;
  -- one preferred purchasing contact per supplier: making this one preferred frees the other
  if v_preferred then
    update public.supplier_contacts set preferred = false
     where supplier_id = v_supplier and preferred and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.supplier_contacts (workspace_id, supplier_id, name, role_id, email, phone, note, preferred)
    values (p_workspace_id, v_supplier, v_name, v_role, v_email, v_phone, v_note, v_preferred)
    returning * into v_row;
  else
    update public.supplier_contacts
       set name = v_name, role_id = v_role, email = v_email, phone = v_phone, note = v_note, preferred = v_preferred
     where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'supplier_id', v_row.supplier_id, 'name', v_row.name, 'role_id', v_row.role_id,
                              'email', v_row.email, 'phone', v_row.phone, 'note', v_row.note, 'preferred', v_row.preferred,
                              'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest, v_out);
end;
$function$
