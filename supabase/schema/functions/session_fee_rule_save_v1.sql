-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_rule_save_v1(p_workspace_id uuid, p_request_id uuid, p_rule jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(v_me::text || coalesce(p_rule::text, ''));
  v_done jsonb;
  r public.session_fee_rules;
  o public.session_fee_rules;
  v_used date;
  v_kind text;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_rule', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  if p_rule ->> 'id' is not null then
    select * into o from public.session_fee_rules x where x.workspace_id = p_workspace_id and x.id = (p_rule ->> 'id')::uuid for update;
    if o.id is null then
      perform public.refuse('DKO18', '{"reason": "rule_unknown"}'::jsonb, 'no such rule of this business');
    end if;
    select max(l.day) into v_used from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
     where l.rule_id = o.id and t.state = 'confirmed';
  end if;
  if (p_rule ->> 'remove')::boolean and o.id is not null then
    if v_used is not null then
      perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
    end if;
    -- the lines of a proposal made with it are made again without it
    with gone as (delete from public.session_fee_lines l where l.workspace_id = p_workspace_id and l.rule_id = o.id returning l.statement_id)
    update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select g.statement_id from gone g);
    delete from public.session_fee_rules x where x.id = o.id;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest,
      jsonb_build_object('id', o.id, 'removed', true));
  end if;
  r.engagement_id := (p_rule ->> 'engagement_id')::uuid;
  r.service_id := nullif(p_rule ->> 'service_id', '')::uuid;
  r.basis := p_rule ->> 'basis';
  -- read as a number only once it looks like one
  r.amount_minor := case when p_rule ->> 'amount_minor' ~ '^[0-9]{1,10}$' then (p_rule ->> 'amount_minor')::bigint end;
  if r.basis = 'share' then
    r.amount_minor := 0;
    r.share_points := case when p_rule ->> 'share_points' ~ '^[0-9]{1,5}$' then (p_rule ->> 'share_points')::int end;
  end if;
  r.valid_from := nullif(p_rule ->> 'valid_from', '')::date;
  r.valid_until := nullif(p_rule ->> 'valid_until', '')::date;
  if coalesce(r.basis, '') not in ('session', 'hour', 'share') then
    perform public.refuse('DKO18', '{"reason": "basis"}'::jsonb, 'a fee is per session, per hour or a share of what the class was worth');
  end if;
  if r.basis = 'share' and coalesce(r.share_points, -1) not between 0 and 10000 then
    perform public.refuse('DKO18', '{"reason": "share"}'::jsonb, 'a share is between nothing and the whole, in hundredths of a percent');
  end if;
  if coalesce(r.amount_minor, -1) not between 0 and 2147483647 then
    perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a fee is an amount of zero or more');
  end if;
  if r.valid_from is null or r.valid_until <= r.valid_from then
    perform public.refuse('DKO18', '{"reason": "dates"}'::jsonb, 'a rule starts on a day and ends after it');
  end if;
  if p_rule ->> 'fee_on_confirm' not in ('generate', 'await') then
    perform public.refuse('DKO18', '{"reason": "on_confirm"}'::jsonb, 'a confirmed statement writes the bill or waits for the invoice');
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e
   where e.workspace_id = p_workspace_id and e.id = r.engagement_id;
  if v_kind is null then
    perform public.refuse('DKO18', '{"reason": "engagement_unknown"}'::jsonb, 'no such engagement of this business');
  end if;
  if v_kind not in ('contractor', 'supplied') then
    perform public.refuse('DKO18', '{"reason": "engagement_not_freelance"}'::jsonb, 'only a teacher engaged through a supplier earns a fee');
  end if;
  if r.service_id is not null and not (
       exists (select 1 from public.services s where s.workspace_id = p_workspace_id and s.id = r.service_id and s.offered_as is not null)
       and (not exists (select 1 from public.session_practitioner_engagement_services x where x.engagement_id = r.engagement_id)
            or exists (select 1 from public.session_practitioner_engagement_services x
                        where x.engagement_id = r.engagement_id and x.service_id = r.service_id))) then
    perform public.refuse('DKO18', '{"reason": "service_unknown"}'::jsonb, 'this engagement does not cover the service');
  end if;
  if v_used is not null and ((o.engagement_id, o.service_id, o.basis, o.amount_minor, o.share_points, o.valid_from)
                             is distinct from (r.engagement_id, r.service_id, r.basis, r.amount_minor, r.share_points, r.valid_from)
                             or r.valid_until <= v_used) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
  end if;
  if exists (select 1 from public.session_fee_rules x
              where x.engagement_id = r.engagement_id and x.service_id is not distinct from r.service_id
                and x.id is distinct from o.id
                and daterange(x.valid_from, x.valid_until, '[)') && daterange(r.valid_from, r.valid_until, '[)')) then
    perform public.refuse('DKO18', '{"reason": "rule_overlap"}'::jsonb, 'another rule is in force on these days');
  end if;
  if o.id is null then
    insert into public.session_fee_rules (workspace_id, engagement_id, service_id, basis, amount_minor, share_points, currency, valid_from, valid_until)
    values (p_workspace_id, r.engagement_id, r.service_id, r.basis, r.amount_minor, r.share_points,
            (select w.currency_code from public.workspaces w where w.id = p_workspace_id), r.valid_from, r.valid_until)
    returning * into o;
  else
    update public.session_fee_rules x
       set engagement_id = r.engagement_id, service_id = r.service_id, basis = r.basis, amount_minor = r.amount_minor, share_points = r.share_points,
           -- a changed amount is said in the business's currency of today; an ended rule keeps the one it paid in
           currency = case when v_used is null then (select w.currency_code from public.workspaces w where w.id = p_workspace_id) else x.currency end,
           valid_from = r.valid_from, valid_until = r.valid_until
     where x.id = o.id returning * into o;
  end if;
  -- the choice is the supplier's: it holds for everybody who teaches through them
  update public.suppliers s set fee_on_confirm = p_rule ->> 'fee_on_confirm'
   where p_rule ->> 'fee_on_confirm' is not null and s.fee_on_confirm is distinct from p_rule ->> 'fee_on_confirm'
     and s.workspace_id = p_workspace_id
     and s.id in (select l.supplier_id from public.session_practitioner_engagement_suppliers l where l.engagement_id = o.engagement_id);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest, public.session_fee_rule_json(o));
end;
$function$
