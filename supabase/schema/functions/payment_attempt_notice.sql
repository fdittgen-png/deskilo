-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_attempt_notice(p_workspace_id uuid, p_intent uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_intent public.payment_intents;
  v_notice uuid;
  v_actor uuid;
begin
  select * into v_intent from public.payment_intents
   where id = p_intent and workspace_id = p_workspace_id
   for share;
  if v_intent.id is null or v_intent.status <> 'created' then return; end if;
  select e.id into v_notice from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'payment_attempt_unreadable'
     and e.payload ->> 'intent' = p_intent::text
   order by e.created_at, e.id limit 1;
  if v_notice is not null then
    update public.events
       set payload = (payload - 'ended' - 'ended_at') || jsonb_build_object('reason', p_reason)
     where id = v_notice
       and (payload ? 'ended' or payload ->> 'reason' is distinct from p_reason);
    return;
  end if;
  select m.id into v_actor from public.members m
   where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  if v_actor is null then return; end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'payment_attempt_unreadable', 'created', v_actor, v_actor,
          jsonb_build_object('intent', v_intent.id, 'member_id', v_intent.member_id,
                             'reference', v_intent.reference,
                             'provider', v_intent.provider, 'amount_cents', v_intent.amount_cents,
                             'currency', v_intent.currency, 'reason', p_reason),
          'applied')
  on conflict ((payload ->> 'intent')) where type = 'payment_attempt_unreadable' do nothing;
end;
$function$
