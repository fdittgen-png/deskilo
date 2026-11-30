-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_originals_sweep_claim_v1(p_lease_seconds integer)
 RETURNS TABLE(lease_token uuid, mode text, candidates jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_token uuid := gen_random_uuid();
  v_named text;
  v_candidates jsonb;
begin
  if p_lease_seconds is null or p_lease_seconds < 1 then
    raise exception 'a lease is required' using errcode = '22023';
  end if;
  insert into public.maintenance_state (job) values ('invoice-originals-sweep')
  on conflict do nothing;
  update public.maintenance_state
     set lease_token = v_token,
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_attempt_at = now()
   where job = 'invoice-originals-sweep'
     and (lease_until is null or lease_until < now());
  if not found then
    return;
  end if;
  -- Every stored path, from every listed column.
  select string_agg(format('select %I::text as p from public.%I where %I is not null',
                           c.column_name, c.table_name, c.column_name), ' union all ')
    into v_named
    from public.storage_path_columns() c;
  execute format($q$
    select coalesce(jsonb_agg(jsonb_build_object('name', o.name, 'created_at', o.created_at)
                              order by o.created_at, o.name), '[]'::jsonb)
      from (select o.name, o.created_at
              from storage.objects o
             where o.bucket_id = 'invoice-originals'
               and o.name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{64}\.pdf$'
               and o.created_at < now() - public.invoice_original_orphan_age()
               and not exists (select 1 from (%s) n where n.p = o.name)
             order by o.created_at, o.name
             limit public.invoice_original_sweep_cap()) o
  $q$, v_named) into v_candidates;
  return query
  select v_token,
         case when (public.setting_value(null, 'records.invoice_originals_sweep') #>> '{}') = 'remove'
              then 'remove' else 'report' end,
         v_candidates;
end;
$function$
