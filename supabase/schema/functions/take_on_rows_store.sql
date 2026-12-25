-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_rows_store(p_batch take_on_batches, p_rows jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with entered as (
    select coalesce((t.e ->> 'line')::int, t.n::int) line, t.e - 'line' data,
           btrim(coalesce(t.e ->> case when p_batch.kind = 'stock' then 'item' else 'key' end, '')) name,
           btrim(coalesce(t.e ->> 'place', '')) place,
           -- "FR 40 303 265 045" and "fr40303265045" are one number; "n/a" on two lines is none
           case when t.e ->> 'vat_id' ~ '[0-9]' then upper(public.take_on_alike(t.e ->> 'vat_id')) end vat,
           nullif(btrim(t.e ->> 'number'), '') supplier_number,
           nullif(btrim(t.e ->> 'barcode'), '') barcode
      from jsonb_array_elements(p_rows) with ordinality t(e, n)
  ), first as (
    select e.*,
           min(line) over (partition by name, place) name_line,
           case when vat is not null then min(line) over (partition by vat) end vat_line,
           case when supplier_number is not null then min(line) over (partition by supplier_number) end number_line,
           case when barcode is not null then min(line) over (partition by barcode) end barcode_line
      from entered e
  ), judged as (
    select f.*, j.*
      from first f
      cross join lateral (select
        case when p_batch.kind = 'stock' then 'item' else 'key' end key_field) k
      left join lateral (
        select x.field, x.reason, x.first_line
          from (values (1, name = '', k.key_field, 'missing', null::int),
                       (2, char_length(name) > 100, k.key_field, 'too_long', null),
                       (3, char_length(place) > 500, 'place', 'too_long', null),
                       (4, name_line < line, k.key_field, 'repeated', name_line),
                       (5, vat_line < line, 'vat_id', 'repeated', vat_line),
                       (6, number_line < line, 'number', 'repeated', number_line),
                       (7, barcode_line < line, 'barcode', 'repeated', barcode_line)) x(rank, holds, field, reason, first_line)
         where x.holds order by x.rank limit 1) j on true
  )
  insert into public.take_on_rows (workspace_id, batch_id, line, key, data, verdict, refusal)
  select p_batch.workspace_id, p_batch.id, line,
         case when p_batch.kind = 'stock' and name <> '' then jsonb_build_array(left(name, 100), left(place, 500))::text
              else left(name, 100) end,
         data, case when reason is not null then 'refused' end,
         case when reason is not null then jsonb_strip_nulls(jsonb_build_object(
           'code', 'DKG11', 'field', field, 'reason', reason, 'line', first_line,
           'message', case reason when 'missing' then 'the line has no ' || field
                                  when 'too_long' then 'the ' || field || ' is too long'
                                  else 'the ' || field || ' stands in line ' || first_line || ' already' end)) end
    from judged
  on conflict (batch_id, line) do update
     set data = excluded.data, verdict = excluded.verdict, refusal = excluded.refusal, remarks = '[]'::jsonb
   where take_on_rows.data is null and take_on_rows.record_id is null and take_on_rows.key = excluded.key;
$function$
