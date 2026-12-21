-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_contact_set(p_workspace_id uuid, p_subject uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_sent jsonb := p_header -> 'contact';
  v_row public.customer_contacts;
begin
  if coalesce(v_sent, 'null'::jsonb) = 'null'::jsonb then
    return p_header;
  end if;
  if nullif(v_sent ->> 'contact_id', '') is not null then
    select * into v_row from public.customer_contacts
     where id = (v_sent ->> 'contact_id')::uuid and workspace_id = p_workspace_id;
    if v_row.id is not null and v_row.member_id <> p_subject then
      raise exception 'the contact of an order is one of its customer''s' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    if v_row.id is not null then
      return p_header || jsonb_build_object('contact', jsonb_build_object('contact_id', v_row.id, 'name', v_row.name,
                                                                          'email', v_row.email, 'phone', v_row.phone));
    end if;
  end if;
  return p_header || jsonb_build_object('contact', jsonb_build_object('contact_id', null,
    'name', btrim(v_sent ->> 'name'), 'email', btrim(coalesce(v_sent ->> 'email', '')),
    'phone', btrim(coalesce(v_sent ->> 'phone', ''))));
end;
$function$
