-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_discount_approve_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision integer, p_item_id uuid, p_discount_percent text, p_approver_member_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_pct numeric;
  v_approver public.members;
  v_pin_hash text;
  v_ok boolean;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_recent int;
  v_hour int;
  v_day int;
  v_id uuid;
  v_qty numeric;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_discount_percent, '') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  v_pct := p_discount_percent::numeric;
  if v_pct <= 0 or v_pct > 100 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  -- the approval is for the sale the till shows: one that changed meanwhile is asked again
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the approval covers the quantity the sale holds of the item now, never more
  select sum(l.quantity) into v_qty from public.counter_receipt_lines l where l.receipt_id = v_rec.id and l.item_id = p_item_id;
  if v_qty is null or v_qty <= 0 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
  end if;
  select * into v_approver from public.members m
   where m.id = p_approver_member_id and m.workspace_id = p_workspace_id and m.status = 'active';
  if v_approver.id is null or not public.member_has_permission(v_approver.id, 'approveCounterDiscounts') then
    return jsonb_build_object('ok', false, 'reason', 'not_allowed');
  end if;
  -- one bcrypt operation for every attempt, a PIN set or not; the dummy is not a credential and matches nothing
  select k.pin_hash into v_pin_hash from public.account_badge_pins k where k.user_id = v_approver.user_id;
  v_ok := coalesce(extensions.crypt(coalesce(p_pin, ''), coalesce(nullif(v_pin_hash, ''),
    '$2a$10$2plMicy7EHI.UoIbbvMoN.1Qo8HHEaVimd3U1x43GzYgUfyETw.H.')) = v_pin_hash, false);
  -- the wrong PINs of this person, in every business they approve in, lock their approvals as a badge's lock it: the
  -- window, twice as many in an hour, three times as many in a day
  perform pg_advisory_xact_lock(hashtextextended('counter-discount-pin:' || v_approver.user_id::text, 0));
  select count(*) filter (where a.decided_at > now() - make_interval(mins => v_window)),
         count(*) filter (where a.decided_at > now() - make_interval(hours => 1)), count(*)
    into v_recent, v_hour, v_day
    from public.counter_discount_approvals a join public.members m on m.id = a.approver_member_id
   where m.user_id = v_approver.user_id and a.outcome = 'wrong_pin' and a.decided_at > now() - make_interval(days => 1);
  if v_recent >= v_failures or v_hour >= 2 * v_failures or v_day >= 3 * v_failures then
    return jsonb_build_object('ok', false, 'reason', 'locked');
  end if;
  insert into public.counter_discount_approvals (workspace_id, receipt_id, receipt_revision, item_id, discount_percent,
                                                 quantity, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, v_rec.id, v_rec.revision, p_item_id, v_pct, v_qty, v_approver.id, v_me,
          case when v_ok then 'approved' else 'wrong_pin' end)
  returning id into v_id;
  if not v_ok then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$function$
