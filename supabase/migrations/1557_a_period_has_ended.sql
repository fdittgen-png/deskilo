-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release that asks for a period whose last day is today hears the refusal it already knows, in the same words)
--
-- A period of the books is closed once it has ended: its last day is before today of the business. On the last day itself a
-- payment or a sale can still come in, and a closed period would refuse it. The refusal says why and from which day the
-- period can be closed. Periods that are closed already stay closed.

-- An owner closes a period.
-- restates 0504
create or replace function public.close_book_period_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  p public.book_periods;
begin
  v_me := public.book_actor(p_workspace_id, true);
  perform pg_advisory_xact_lock(hashtext('book-periods:' || p_workspace_id));
  if p_from is null or p_to is null or p_to < p_from then
    perform public.refuse('DKB09', '{"reason": "backwards"}'::jsonb, 'the period ends before it starts');
  end if;
  if p_to >= public.workspace_today(p_workspace_id) then
    perform public.refuse('DKB09', jsonb_build_object('reason', 'not_over', 'from', p_to + 1), 'a period that has not ended cannot be closed');
  end if;
  if exists (select 1 from public.book_periods x
              where x.workspace_id = p_workspace_id and x.reopened_at is null
                and daterange(x.period_from, x.period_to, '[]') && daterange(p_from, p_to, '[]')) then
    perform public.refuse('DKB09', '{"reason": "overlap"}'::jsonb, 'part of this period is already closed');
  end if;
  insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
  values (p_workspace_id, p_from, p_to, 'owner', v_me) returning * into p;
  return public.book_period_json(p);
end;
$fn$;

-- Filing a VAT return closes its period where the business keeps periods, so the return is filed once the period is over.
-- restates 0504
create or replace function public.book_period_vat_close()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.status = 'filed' and old.status is distinct from 'filed'
     and public.feature_effective(new.workspace_id, 'accountingPeriods')
     and not exists (select 1 from public.book_periods p
                      where p.workspace_id = new.workspace_id and p.reopened_at is null
                        and daterange(p.period_from, p.period_to, '[]') && daterange(new.period_start, new.period_end, '[]')) then
    -- HMRC decides by itself whether a period has ended, and answered with a receipt before this row is written: a refusal
    -- here would lose the proof of a return that is filed.
    if new.period_end >= public.workspace_today(new.workspace_id) and new.submitted_channel is distinct from 'hmrc_mtd' then
      perform public.refuse('DKB09', jsonb_build_object('reason', 'not_over', 'what', 'return', 'from', new.period_end + 1),
                            'the period of this return has not ended');
    end if;
    insert into public.book_periods (workspace_id, period_from, period_to, reason)
    values (new.workspace_id, new.period_start, new.period_end, 'vat_filed');
  end if;
  return new;
end;
$fn$;

revoke execute on function public.close_book_period_v1(uuid, date, date) from public, anon;
revoke execute on function public.book_period_vat_close() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1557);
