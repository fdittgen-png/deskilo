-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contact_save_v1(p_workspace_id uuid, p_request_id uuid, p_contact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_digest text;
  v_done jsonb;
  v_row public.customer_contacts;
  v_subject uuid;
  v_name text;
  v_function text;
  v_email text;
  v_phone text;
  v_note text;
  v_preferred boolean;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  if p_contact is null or jsonb_typeof(p_contact) <> 'object' then
    raise exception 'a contact is an object of named fields' using errcode = 'DKQ06', detail = 'contact';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_contact::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_contact ->> 'id', '') is not null then
    if (p_contact ->> 'id') !~ v_uuid then
      raise exception 'a contact is named by its identity' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    select * into v_row from public.customer_contacts
     where id = (p_contact ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    if p_contact ? 'revision' and (p_contact ->> 'revision') is distinct from v_row.revision::text then
      raise exception 'the contact changed since it was read' using errcode = 'DKQ02';
    end if;
    v_subject := v_row.member_id;
  else
    if coalesce(p_contact ->> 'subject_id', '') !~ v_uuid then
      raise exception 'a contact names its customer' using errcode = 'DKQ06', detail = 'subject_id';
    end if;
    v_subject := (p_contact ->> 'subject_id')::uuid;
    if not public.billing_customer_ok(p_workspace_id, v_subject) then
      raise exception 'unknown billing subject' using errcode = 'DKU04';
    end if;
  end if;
  -- a field sent is the new value, a field not sent keeps the stored one (or its default, for a new contact)
  v_name := case when p_contact ? 'name' then btrim(coalesce(p_contact ->> 'name', '')) else coalesce(v_row.name, '') end;
  v_function := case when p_contact ? 'function' then btrim(coalesce(p_contact ->> 'function', ''))
                     else coalesce(v_row.function, '') end;
  v_email := case when p_contact ? 'email' then btrim(coalesce(p_contact ->> 'email', '')) else coalesce(v_row.email, '') end;
  v_phone := case when p_contact ? 'phone' then btrim(coalesce(p_contact ->> 'phone', '')) else coalesce(v_row.phone, '') end;
  v_note := case when p_contact ? 'note' then btrim(coalesce(p_contact ->> 'note', '')) else coalesce(v_row.note, '') end;
  v_preferred := case when p_contact ? 'preferred' then coalesce((p_contact ->> 'preferred') = 'true', false)
                      else coalesce(v_row.preferred, false) end;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a contact has a name of 1 to 120 characters' using errcode = 'DKQ06', detail = 'name';
  end if;
  if char_length(v_function) > 60 then
    raise exception 'a function is at most 60 characters' using errcode = 'DKQ06', detail = 'function';
  end if;
  -- the address form the supplier contacts and the e-mails of the business take
  if v_email <> '' and (char_length(v_email) > 254
                        or v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$') then
    raise exception 'the e-mail of a contact is an address' using errcode = 'DKQ06', detail = 'email';
  end if;
  if char_length(v_phone) > 40 then
    raise exception 'a phone is at most 40 characters' using errcode = 'DKQ06', detail = 'phone';
  end if;
  if char_length(v_note) > 200 then
    raise exception 'a note is at most 200 characters' using errcode = 'DKQ06', detail = 'note';
  end if;
  if v_preferred and v_row.retired_at is not null then
    raise exception 'a retired contact is not the preferred one' using errcode = 'DKQ06', detail = 'preferred';
  end if;
  -- one preferred contact per customer: making this one preferred frees the other, whose revision moves too
  if v_preferred then
    update public.customer_contacts set preferred = false, revision = revision + 1
     where member_id = v_subject and preferred and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.customer_contacts (workspace_id, member_id, name, function, email, phone, note, preferred)
    values (p_workspace_id, v_subject, v_name, v_function, v_email, v_phone, v_note, v_preferred)
    returning * into v_row;
  else
    update public.customer_contacts
       set name = v_name, function = v_function, email = v_email, phone = v_phone, note = v_note,
           preferred = v_preferred, revision = revision + 1
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_save', v_digest,
                               public.customer_contact_json(v_row));
end;
$function$
