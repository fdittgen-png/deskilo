-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_run_keep(p_job text, p_started_at timestamp with time zone, p_done integer, p_failures jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_last public.maintenance_runs;
  v_failures jsonb;
  v_finished timestamptz;
begin
  if public.business_job_for() is not null then
    perform set_config('deskilo.job_failures', case when p_failures = '[]'::jsonb then '' else p_failures::text end, true);
    return;
  end if;
  -- two runs of one job at once keep their records one after the other
  perform pg_advisory_xact_lock(hashtextextended('maintenance_run_keep:' || p_job, 0));
  select * into v_last from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1;
  -- the latest row is the one that finished last, also when the clock of the server was put back between two runs
  v_finished := greatest(clock_timestamp(), v_last.finished_at + make_interval(secs => 0.000001));
  -- a record that only met another run was not tried: what stood about it still stands, and it is no failure of its own
  select coalesce(jsonb_agg(jsonb_build_object('item', x.item, 'reason', x.reason, 'since', x.since) order by x.item collate "C"), '[]'::jsonb)
    into v_failures
    from (select distinct on (f.item) f.item, case when f.met then b.reason else f.reason end as reason,
                 coalesce(b.since, to_jsonb(p_started_at)) as since
            from (select e ->> 'item' as item, e ->> 'reason' as reason, e ->> 'reason' = 'met_another_run' as met, n
                    from jsonb_array_elements(p_failures) with ordinality t(e, n)) f
            left join (select e ->> 'item' as item, e ->> 'reason' as reason, e -> 'since' as since
                         from jsonb_array_elements(coalesce(v_last.failures, '[]'::jsonb)) t(e)) b on b.item = f.item
           where not f.met or b.item is not null
           order by f.item, f.met, f.n) x;
  if v_last.id is not null and v_last.failures = v_failures then
    if p_done > 0 or v_failures <> '[]'::jsonb then
      update public.maintenance_runs r
         set finished_at = v_finished, repeats = r.repeats + 1,
             counts = jsonb_build_object('done', coalesce((r.counts ->> 'done')::bigint, 0) + p_done,
                                         'failed', jsonb_array_length(v_failures))
       where r.id = v_last.id;
    end if;
  elsif p_done > 0 or v_failures <> '[]'::jsonb or v_last.id is not null then
    insert into public.maintenance_runs (job, started_at, finished_at, counts, failures)
    values (p_job, p_started_at, v_finished,
            jsonb_build_object('done', p_done, 'failed', jsonb_array_length(v_failures)), v_failures);
  end if;
end;
$function$
