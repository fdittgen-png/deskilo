-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_documents_reference_unique()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ref text := lower(btrim(coalesce(new.original_reference, '')));
  v_other uuid;
begin
  if new.kind <> 'bill' or new.supplier_id is null or v_ref = '' then
    return new;
  end if;
  -- a row that keeps its supplier and reference is not judged again (a pair recorded before 1152 stays editable)
  if tg_op = 'UPDATE' and old.kind = 'bill' and old.supplier_id is not distinct from new.supplier_id
     and lower(btrim(coalesce(old.original_reference, ''))) = v_ref then
    return new;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'purchase_reference:' || new.workspace_id::text || ':' || new.supplier_id::text || ':' || v_ref, 0));
  select d.id into v_other from public.purchase_documents d
   where d.workspace_id = new.workspace_id and d.supplier_id = new.supplier_id and d.kind = 'bill'
     and lower(btrim(d.original_reference)) = v_ref and d.id <> new.id
   limit 1;
  if v_other is not null then
    perform public.refuse('DKX09',
      jsonb_build_object('reference', btrim(new.original_reference), 'purchase_id', v_other),
      'this supplier invoice reference is already recorded for this supplier');
  end if;
  return new;
end;
$function$
