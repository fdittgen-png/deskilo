-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_usual_steps(p_workspace_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select array_remove(array[
    -- the creation wrote country, currency and time zone: right as a rule, but nobody has looked at them here
    'basics',
    case when w.booking_rules -> 'open_weekdays' = public.column_start_value('public.workspaces', 'booking_rules') -> 'open_weekdays'
          and not w.booking_rules ?| array['work_start_minutes', 'half_boundary_minutes', 'work_end_minutes', 'half_day_hours', 'full_day_hours']
         then 'hours' end,
    case when w.subscription_levels = public.column_start_value('public.workspaces', 'subscription_levels')
          and not exists (
            (select b.from_pct, b.to_pct, b.fee_cents, b.overage_fee_cents from public.fee_bands b where b.workspace_id = w.id
             except select d.from_pct, d.to_pct, d.fee_cents, d.overage_fee_cents from public.default_fee_bands() d)
            union all
            (select d.from_pct, d.to_pct, d.fee_cents, d.overage_fee_cents from public.default_fee_bands() d
             except select b.from_pct, b.to_pct, b.fee_cents, b.overage_fee_cents from public.fee_bands b where b.workspace_id = w.id))
         then 'pricing' end,
    case when not exists (select 1 from public.number_sequences s cross join lateral public.number_sequence_defaults(s.journal) d
                           where s.workspace_id = w.id
                             and (s.prefix, s.date_part, s.reset, to_jsonb(s.suffix), to_jsonb(s.digits))
                                 is distinct from (d.prefix, d.date_part, d.reset,
                                   public.column_start_value('public.number_sequences', 'suffix'),
                                   public.column_start_value('public.number_sequences', 'digits')))
         then 'numbering' end,
    -- Everything one creation writes carries one time: a rate or a regime written with the business has the stamp of the
    -- business, one that a person wrote or changed later has another.
    case when coalesce(w.vat_regime_confirmed_at, w.created_datetime) = w.created_datetime
          and not exists (select 1 from public.vat_rates r where r.workspace_id = w.id
                             and (r.created_datetime, r.modified_datetime) is distinct from (w.created_datetime, w.created_datetime))
         then 'vat' end,
    case when not exists (select 1 from public.validation_policies p where p.workspace_id = w.id) then 'approvals' end
  ], null)
    from public.workspaces w where w.id = p_workspace_id
$function$
