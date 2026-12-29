-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_v1(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_utc_days datemultirange;
  v_a timestamptz;
  v_b timestamptz;
  v_name text;
  v_section jsonb;
  v_sections jsonb := '{}'::jsonb;
  v_answer jsonb;
begin
  -- Who may ask and what for is settled here, outside the sections: nothing below turns a refusal into a reason.
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 3660 then
    raise exception 'a period runs from a day to a later one, at most ten years on' using errcode = 'DKN02', detail = 'period';
  end if;
  if not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  -- The days are the business's own, from midnight to midnight there. The books of periods closed while they counted in
  -- UTC keep those days (posting_day); the receivables do not, as the customers' statements do not.
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_a := p_from::timestamp at time zone v_tz;
  v_b := (p_to + 1)::timestamp at time zone v_tz;
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;

  foreach v_name in array array['receivables', 'postings', 'provider', 'checks', 'exports'] loop
    begin
      v_section := case v_name
        when 'receivables' then public.period_check_receivables(p_workspace_id, p_issuer_site_id, v_a, v_b)
        when 'postings' then public.period_check_till(public.period_check_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days),
                                                          p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz)
        when 'provider' then public.period_check_fees(public.period_check_provider(p_workspace_id, v_a, v_b),
                                                      p_workspace_id, p_issuer_site_id, p_from, p_to)
        when 'checks' then public.period_check_checks(p_workspace_id, v_a, v_b)
        else public.period_check_exports(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days) end;
    exception
      -- a refusal of access is the answer to the whole question, not the state of one section
      when insufficient_privilege or sqlstate 'DKN01' then raise;
      -- The failures of a reading, by their class: a rule of the business that refuses (DK), a function that raises, wrong
      -- data, a missing object, a limit. Anything else, as a statement stopped for its time or a lost connection, fails
      -- the whole check: that is no answer about one section.
      when sqlstate 'DK000' or plpgsql_error or data_exception or cardinality_violation or integrity_constraint_violation
        or syntax_error_or_access_rule_violation or feature_not_supported or program_limit_exceeded or insufficient_resources
        or internal_error then
      v_section := jsonb_build_object('state', 'unavailable', 'reason', sqlerrm, 'code', sqlstate);
    end;
    -- a section that answers nothing has not been read
    v_sections := v_sections || jsonb_build_object(v_name,
      coalesce(v_section, jsonb_build_object('state', 'unavailable', 'reason', 'no answer', 'code', '')));
  end loop;

  v_answer := jsonb_build_object('workspace_id', p_workspace_id, 'issuer_site_id', p_issuer_site_id, 'from', p_from, 'to', p_to, 'time_zone', v_tz,
    'state', case when exists (select 1 from jsonb_each(v_sections) s where s.value ->> 'state' = 'unavailable') then 'unavailable'
                  when exists (select 1 from jsonb_each(v_sections) s where s.value ->> 'state' is distinct from 'clean') then 'differences'
                  else 'clean' end) || v_sections;
  -- The digest is of everything but the moment of reading: the same figures have the same digest, so a later reading
  -- tells whether anything changed. The moment is the start of the transaction, never later than what was read.
  return v_answer || jsonb_build_object('digest', encode(sha256(convert_to(v_answer::text, 'UTF8')), 'hex'), 'read_at', now());
end
$function$
