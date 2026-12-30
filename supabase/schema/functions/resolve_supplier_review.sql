-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolve_supplier_review(p_candidate_id uuid, p_supplier_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.supplier_review_candidates;
  v_member uuid;
  v_id uuid := p_supplier_id;
begin
  select * into v_c from public.supplier_review_candidates where id = p_candidate_id for update;
  if v_c.id is null then raise exception 'unknown review candidate'; end if;
  v_member := public.supplier_guard(v_c.workspace_id);
  if v_c.status <> 'open' then raise exception 'this candidate was already resolved'; end if;
  if v_id is null then
    insert into public.suppliers (workspace_id, supplier_number, name, tax_id_entered, created_by)
    values (v_c.workspace_id, public.supplier_next_number(v_c.workspace_id),
            left(btrim(v_c.source_name), 300), v_c.source_identifier, v_member)
    returning id into v_id;
  elsif not exists (select 1 from public.suppliers s
                     where s.id = v_id and s.workspace_id = v_c.workspace_id) then
    raise exception 'that supplier is not of this space';
  end if;
  update public.einvoice_inbox set supplier_id = v_id
   where id = v_c.source_id and workspace_id = v_c.workspace_id;
  update public.supplier_review_candidates
     set status = 'resolved', resolved_supplier_id = v_id, resolved_by = v_member, resolved_at = public.business_now(v_c.workspace_id)
   where id = p_candidate_id;
  return v_id;
end;
$function$
