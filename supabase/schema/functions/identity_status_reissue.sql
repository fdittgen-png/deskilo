-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_reissue()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_row record;
  v_target uuid;
  v_count int := 0;
  v_n int;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_row in
    select s.subject, s.status
      from (select distinct on (o.subject) o.subject, o.status, o.issued_at
              from public.identity_status_outbox o
             order by o.subject, o.revision desc) s
     where s.issued_at <= now() - v_every and s.status in ('suspended', 'erased')
  loop
    v_n := 0;
    begin
      if v_row.status = 'suspended' then
        -- while the person is still suspended, to every installation they are linked to
        perform 1 from auth.users u
         where u.id = v_row.subject::uuid and u.deleted_at is null and u.banned_until > now() for share;
        if found then
          for v_target in select t from public.identity_status_linked_targets(v_row.subject::uuid) t
                           where not exists (select 1 from public.identity_status_outbox w
                                              where w.subject = v_row.subject and w.target_installation_id = t
                                                and w.state in ('pending', 'sent') and w.valid_until > now()) loop
            v_n := v_n + public.identity_status_issue_one(v_row.subject, 'suspended', v_target);
          end loop;
        end if;
      else
        -- an erasure goes on to each installation that is enrolled, has not acknowledged it or
        -- refused it for good, and has no issue still waiting
        for v_target in select distinct o.target_installation_id from public.identity_status_outbox o
                         where o.subject = v_row.subject and o.status = 'erased'
                           and exists (select 1 from public.enrolled_installations e
                                        where e.installation_id = o.target_installation_id and e.enabled)
                           and not exists (select 1 from public.identity_status_outbox d
                                            where d.subject = o.subject and d.status = 'erased'
                                              and d.target_installation_id = o.target_installation_id
                                              and (d.state in ('delivered', 'refused')
                                                   or (d.state in ('pending', 'sent') and d.valid_until > now()))) loop
          v_n := v_n + public.identity_status_issue_one(v_row.subject, 'erased', v_target);
        end loop;
      end if;
      v_count := v_count + v_n;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('person', v_row.subject, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('identity-status-reissue', v_started, v_count, v_failures);
  return v_count;
end;
$function$
