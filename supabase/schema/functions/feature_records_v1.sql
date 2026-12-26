-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_records_v1(p_workspace uuid, p_keys text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unknown text;
  v_out jsonb := '[]'::jsonb;
  v_feature text;
  v_source record;
  v_rows text;
  v_count bigint;
  v_records bigint;
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null, 'only an owner changes the features');
  select string_agg(coalesce(k.key, 'null'), ', ') into v_unknown
    from unnest(p_keys) k(key)
   where not exists (select 1 from public.feature_registry_entries e where e.feature_key = k.key);
  if v_unknown is not null then
    raise exception 'unknown feature key %', v_unknown using errcode = 'DKN02', detail = 'feature_key';
  end if;
  for v_feature in select e.feature_key from public.feature_registry_entries e
                    where e.feature_key = any (p_keys) order by e.feature_key collate "C" loop
    v_records := 0;
    for v_source in select s.table_name, s.only_rows from public.feature_record_sources() s where s.feature_key = v_feature loop
      v_rows := case v_source.only_rows
        when 'own_booking' then $r$not r.rented$r$
        when 'rental' then $r$r.rented$r$
        when 'class' then $r$r.origin <> 'appointment'$r$
        when 'appointment' then $r$r.origin = 'appointment'$r$
        when 'given_pass' then $r$r.source_kind <> 'migrated'$r$
        when 'member_invoice' then $r$r.source = 'monthly' and r.credit_of_invoice_id is null$r$
        when 'customer_invoice' then $r$r.source <> 'monthly' and r.credit_of_invoice_id is null$r$
        when 'credit_note' then $r$r.credit_of_invoice_id is not null$r$
        when 'stock_item' then $r$r.stockable$r$
        when 'plain_service' then $r$not r.stockable$r$
        when 'named_lot' then $r$(r.lot_code <> '' or r.expires_on is not null)$r$
        when 'first_revision' then $r$r.revision = 1$r$
        when 'member_time' then $r$r.kind = 'Time' and r.worker is not null$r$
        when 'taken_out' then $r$r.reason in ('consumption', 'loss')$r$
        when 'kept_customer' then $r$not exists (select 1 from public.members m where m.id = r.member_id and m.one_time)$r$
        when 'one_time_customer' then $r$exists (select 1 from public.members m where m.id = r.member_id and m.one_time)$r$
      end;
      -- a word nobody explains must not count the rows of another function
      if v_rows is null and v_source.only_rows is not null then
        raise exception 'the rows "%" of % are not explained', v_source.only_rows, v_source.table_name using errcode = 'XX000';
      end if;
      execute format('select count(*) from public.%I r where r.workspace_id = $1', v_source.table_name) || coalesce(' and ' || v_rows, '')
        into v_count using p_workspace;
      v_records := v_records + v_count;
    end loop;
    if v_records > 0 then
      v_out := v_out || jsonb_build_object('feature', v_feature, 'records', v_records);
    end if;
  end loop;
  return v_out;
end;
$function$
