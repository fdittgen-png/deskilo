-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_loose text[];
begin
  if tg_op in ('DELETE', 'TRUNCATE') then
    perform public.refuse('DKL17', jsonb_build_object('reason', 'kept', 'table', tg_table_name), 'these rows are kept');
  end if;
  v_loose := case tg_table_name
    when 'counter_journal_entries' then array['key_id', 'signature', 'signature_algo', 'signed_at']
    when 'counter_journal_keys' then array['retired_at']
    when 'counter_grand_totals' then array['sales_minor', 'corrections_minor', 'receipts']
  end;
  if (to_jsonb(new) - public.system_column_names() - v_loose) is distinct from (to_jsonb(old) - public.system_column_names() - v_loose) then
    perform public.refuse('DKL17', jsonb_build_object('reason', 'immutable', 'table', tg_table_name), 'these rows are never changed');
  end if;
  if tg_table_name = 'counter_journal_entries' and to_jsonb(old) ->> 'signature' <> ''
     and (to_jsonb(new) ->> 'signature', to_jsonb(new) ->> 'key_id', to_jsonb(new) ->> 'signed_at')
         is distinct from (to_jsonb(old) ->> 'signature', to_jsonb(old) ->> 'key_id', to_jsonb(old) ->> 'signed_at') then
    perform public.refuse('DKL17', '{"reason": "signed_once"}'::jsonb, 'a journal entry is signed once');
  end if;
  if tg_table_name = 'counter_journal_keys' and (to_jsonb(old) ->> 'retired_at') is not null
     and (to_jsonb(new) ->> 'retired_at') is distinct from (to_jsonb(old) ->> 'retired_at') then
    perform public.refuse('DKL17', '{"reason": "retired"}'::jsonb, 'a retired key stays retired');
  end if;
  if tg_table_name = 'counter_grand_totals'
     and ((to_jsonb(new) ->> 'sales_minor')::bigint < (to_jsonb(old) ->> 'sales_minor')::bigint
       or (to_jsonb(new) ->> 'corrections_minor')::bigint < (to_jsonb(old) ->> 'corrections_minor')::bigint
       or (to_jsonb(new) ->> 'receipts')::bigint < (to_jsonb(old) ->> 'receipts')::bigint) then
    perform public.refuse('DKL17', '{"reason": "grows"}'::jsonb, 'a perpetual total only grows');
  end if;
  return new;
end;
$function$
