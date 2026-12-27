-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.propose_price_negotiation(p_member_id uuid, p_fee_cents integer DEFAULT NULL::integer, p_overage_fee_cents integer DEFAULT NULL::integer, p_discount_percent numeric DEFAULT NULL::numeric, p_note text DEFAULT ''::text, p_valid_from date DEFAULT NULL::date, p_subscription_pct integer DEFAULT NULL::integer, p_items jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_actor public.members;
  v_valid_from date;
  v_event_id uuid;
  v_id uuid;
  v_items jsonb := coalesce(p_items, '{}'::jsonb);
  v_kind text;
  v_key text;
  v_val jsonb;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member'; end if;
  select * into v_actor from public.members
    where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member'; end if;
  if not (v_actor.is_owner or public.has_permission(v_member.workspace_id, 'manageNegotiations')) then
    raise exception 'only the owner or a member with the manageNegotiations permission may propose a deal';
  end if;
  if v_actor.id = v_member.id then
    raise exception 'a deal is proposed for someone else';
  end if;
  if not public.feature_effective(v_member.workspace_id, 'priceNegotiations') then
    raise exception 'price negotiations are off in this workspace';
  end if;
  if p_subscription_pct is not null and p_subscription_pct not between 1 and 100 then
    raise exception 'occupation must be between 1 and 100 percent';
  end if;
  -- Items: only services/packages of this workspace, whole non-negative cents.
  for v_kind, v_val in select * from jsonb_each(v_items) loop
    if v_kind not in ('services', 'packages') then
      raise exception 'unknown item kind %', v_kind;
    end if;
    for v_key in select jsonb_object_keys(v_val) loop
      if (v_val ->> v_key) !~ '^\d+$' then
        raise exception 'item price must be whole cents';
      end if;
      if v_kind = 'services' and not exists (select 1 from public.services s
           where s.id = v_key::uuid and s.workspace_id = v_member.workspace_id) then
        raise exception 'unknown service %', v_key;
      end if;
      if v_kind = 'packages' and not exists (select 1 from public.packages p
           where p.id = v_key::uuid and p.workspace_id = v_member.workspace_id) then
        raise exception 'unknown package %', v_key;
      end if;
    end loop;
  end loop;
  if p_fee_cents is null and p_overage_fee_cents is null and p_discount_percent is null
     and p_subscription_pct is null and v_items = '{}'::jsonb then
    raise exception 'nothing negotiated';
  end if;
  if exists (select 1 from public.price_negotiations
              where member_id = p_member_id and status = 'pending') then
    raise exception 'a proposal is already awaiting validation';
  end if;
  v_valid_from := coalesce(p_valid_from, date_trunc('month', public.workspace_today(v_member.workspace_id))::date);

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    v_member.workspace_id, 'price_negotiation', 'submitted', v_actor.id, v_member.id,
    jsonb_build_object(
      'fee_cents', p_fee_cents,
      'overage_fee_cents', p_overage_fee_cents,
      'discount_percent', p_discount_percent,
      'subscription_pct', p_subscription_pct,
      'previous_subscription_pct', v_member.subscription_pct,
      'items', v_items,
      'item_count', (select count(*) from jsonb_each(coalesce(v_items -> 'services', '{}'::jsonb)))
                  + (select count(*) from jsonb_each(coalesce(v_items -> 'packages', '{}'::jsonb))),
      'note', coalesce(p_note, ''),
      'valid_from', v_valid_from,
      'default', public.default_tariff_of(p_member_id)),
    'pending')
  returning id into v_event_id;

  insert into public.price_negotiations
    (workspace_id, member_id, fee_cents, overage_fee_cents, discount_percent,
     subscription_pct, previous_subscription_pct, items,
     note, valid_from, status, event_id, proposed_by)
  values (v_member.workspace_id, v_member.id, p_fee_cents, p_overage_fee_cents,
          p_discount_percent, p_subscription_pct, v_member.subscription_pct, v_items,
          coalesce(p_note, ''), v_valid_from, 'pending', v_event_id, v_actor.id)
  returning id into v_id;
  return v_id;
end;
$function$
