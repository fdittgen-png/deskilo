-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_fee_kinds_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_kept_to date;
  v_first date;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  -- a file made since the fees follow this rule counts once its days are over: one of a whole year is no reason to wait for the next
  select max(x.period_to) into v_kept_to
    from (select bp.period_to from public.book_periods bp
           where bp.workspace_id = p_workspace_id and (bp.reopened_at is null or bp.fee_vat_always)
          union all
          select be.period_to from public.book_exports be
           where be.workspace_id = p_workspace_id and (be.fee_vat_always or be.period_to < v_today)) x;
  select min(f.day) into v_first from public.provider_fees(p_workspace_id, null, null) f;
  return jsonb_build_object(
    'first_open_day', coalesce(v_kept_to + 1, v_first, v_today),
    'providers', coalesce((
      select jsonb_agg(jsonb_build_object('provider', p.provider, 'choices', coalesce((
               select jsonb_agg(jsonb_build_object('kind', k.kind, 'effective_from', k.effective_from) order by k.effective_from desc)
                 from (select distinct on (c.effective_from) c.kind, c.effective_from from public.provider_fee_kinds c
                        where c.workspace_id = p_workspace_id and c.provider = p.provider
                        order by c.effective_from, c.chosen_at desc) k), '[]'::jsonb)) order by p.provider)
        from (select c.provider from public.payment_credentials c where c.workspace_id = p_workspace_id
              union select f.provider from public.provider_fees(p_workspace_id, null, null) f
              union select k.provider from public.provider_fee_kinds k where k.workspace_id = p_workspace_id) p), '[]'::jsonb));
end;
$function$
