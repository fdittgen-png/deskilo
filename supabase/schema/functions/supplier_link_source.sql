-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_link_source(p_source_table text, p_source_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.einvoice_inbox;
  v_ident jsonb;
  v_value text;
  v_reason text;
  v_hint uuid[];
  v_id uuid;
  v_member uuid;
begin
  if p_source_table <> 'einvoice_inbox' then
    raise exception 'unknown supplier source %', p_source_table;
  end if;
  select * into v_doc from public.einvoice_inbox where id = p_source_id for update;
  if v_doc.id is null then raise exception 'unknown supplier source'; end if;
  if v_doc.supplier_id is not null
     or exists (select 1 from public.supplier_review_candidates c
                 where c.workspace_id = v_doc.workspace_id
                   and c.source_table = p_source_table and c.source_id = p_source_id) then
    return 'skipped';
  end if;
  v_ident := public.supplier_tax_identifier(v_doc.supplier_vat_id);
  if v_ident is null then
    v_reason := case when btrim(v_doc.supplier_vat_id) = '' then 'missing_identifier'
                     else 'unverified_identifier' end;
  else
    v_value := v_ident ->> 'value';
    select coalesce(array_agg(s.id order by s.supplier_number), '{}') into v_hint
      from public.suppliers s
     where s.workspace_id = v_doc.workspace_id and s.tax_identifier = v_value
       and s.tax_id_kind = 'vat_group';
    if cardinality(v_hint) > 0 then v_reason := 'group_identifier'; end if;
  end if;
  if v_reason is not null then
    -- The name only HINTS at who it might be; it never links.
    if v_reason <> 'group_identifier' then
      select coalesce(array_agg(s.id order by s.supplier_number), '{}') into v_hint
        from public.suppliers s
       where s.workspace_id = v_doc.workspace_id
         and lower(btrim(s.name)) = lower(btrim(v_doc.supplier_name));
    end if;
    insert into public.supplier_review_candidates
      (workspace_id, source_table, source_id, reason, source_name, source_identifier, candidate_supplier_ids)
    values (v_doc.workspace_id, p_source_table, p_source_id, v_reason,
            left(v_doc.supplier_name, 300), left(v_doc.supplier_vat_id, 60), v_hint);
    return 'review';
  end if;
  select s.id into v_id from public.suppliers s
   where s.workspace_id = v_doc.workspace_id and s.tax_identifier = v_value and s.tax_id_kind = 'vat';
  if v_id is not null then
    update public.einvoice_inbox set supplier_id = v_id where id = p_source_id;
    return 'linked';
  end if;
  select id into v_member from public.members
   where workspace_id = v_doc.workspace_id and user_id = auth.uid() and status = 'active';
  insert into public.suppliers
    (workspace_id, supplier_number, name, tax_id_entered, tax_identifier, created_by)
  values (v_doc.workspace_id, public.supplier_next_number(v_doc.workspace_id),
          left(btrim(v_doc.supplier_name), 300), left(v_doc.supplier_vat_id, 60), v_value, v_member)
  returning id into v_id;
  update public.einvoice_inbox set supplier_id = v_id where id = p_source_id;
  return 'created';
end;
$function$
