-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_decode(p_frozen jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_version int;
begin
  if coalesce(jsonb_typeof(p_frozen), '') <> 'object' or coalesce(p_frozen ->> 'version', '') !~ '^[0-9]{1,4}$' then
    raise exception 'not a receipt this reader knows' using errcode = 'DKL09';
  end if;
  v_version := (p_frozen ->> 'version')::int;
  if v_version <> 1 then
    raise exception 'a receipt of version % is not read by this reader', v_version using errcode = 'DKL09';
  end if;
  if coalesce(jsonb_typeof(p_frozen -> 'lines'), '') <> 'array' or coalesce(jsonb_typeof(p_frozen -> 'totals'), '') <> 'object'
     or coalesce(p_frozen ->> 'currency', '') !~ '^[A-Z]{3}$' then
    raise exception 'a receipt of version 1 is incomplete' using errcode = 'DKL09';
  end if;
  -- only the keys version 1 defines are read: a later writer's added keys are ignored, never guessed
  return jsonb_build_object(
    'version', 1,
    'number', p_frozen -> 'number',
    'currency', p_frozen -> 'currency',
    'price_basis', p_frozen -> 'price_basis',
    'lines', p_frozen -> 'lines',
    'totals', p_frozen -> 'totals',
    'tax_breakdown', coalesce(p_frozen -> 'tax_breakdown', '[]'::jsonb),
    'source', p_frozen -> 'source',
    'operation', p_frozen -> 'operation',
    'corrects', p_frozen -> 'corrects');
end;
$function$
