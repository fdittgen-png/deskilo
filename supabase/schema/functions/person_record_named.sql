-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.person_record_named(p_workspace uuid, p_kind text, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not coalesce(public.person_record_readable(p_workspace,
                case when p_kind in ('customer', 'client', 'former_member') then 'member' else p_kind end, p_id), false) then null
    when p_kind = 'teacher' then (select jsonb_build_object('name', t.display_name) from public.session_practitioners t where t.id = p_id)
    when p_kind = 'supplier' then (select jsonb_build_object('name', s.name) from public.suppliers s where s.id = p_id)
    when p_kind = 'supplier_contact' then (
      select jsonb_build_object('name', c.name, 'of', jsonb_build_object('kind', 'supplier', 'id', s.id, 'name', s.name))
        from public.supplier_contacts c join public.suppliers s on s.id = c.supplier_id where c.id = p_id)
    when p_kind = 'customer_contact' then (
      select jsonb_build_object('name', c.name, 'of', jsonb_build_object('kind', 'customer', 'id', c.member_id,
               'name', public.person_record_named(p_workspace, 'customer', c.member_id) ->> 'name'))
        from public.customer_contacts c where c.id = p_id)
    else (select jsonb_build_object('name', coalesce(
                   case when m.status = 'customer' then nullif(btrim(b.company), '') end, nullif(public.session_person_name(m), ''), ''))
            from public.members m left join public.billing_parties b on b.member_id = m.id where m.id = p_id) end;
$function$
