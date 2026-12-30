-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustments_v1(p_workspace_id uuid, p_intent_id uuid DEFAULT NULL::uuid, p_all boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with who as (
    select p_workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices'])) as finances
  ), picked as (
    select i.*, w.finances, r.records, r.day, r.waiting
      from public.payment_intents i
      cross join who w
      cross join lateral (
        select jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents, 'currency', a.currency, 'state', a.state,
                 'day', a.occurred_at, 'reported_at', a.first_reported_at, 'holds', a.kind <> 'fee' and public.payment_adjustment_holds(a.state),
                 'waits', w.finances and public.payment_adjustment_waits(a),
                 'answers', case when w.finances then (
                   select coalesce(jsonb_agg(jsonb_build_object('what', s.what, 'owes', s.owes, 'sentence', s.sentence, 'said_at', s.said_at,
                            'said_by', s.said_by_member_id, 'before_turn', s.turns <> a.turns, 'credit_note_id', s.credit_note_id,
                            'credit_note_number', c.number, 'refund_id', s.refund_id, 'refund_cents', f.amount_cents,
                            'refund_paid_at', f.paid_at) order by s.position desc), '[]'::jsonb)
                     from public.payment_adjustment_answers s
                     left join public.invoices c on c.id = s.credit_note_id
                     left join public.credit_note_refunds f on f.id = s.refund_id
                    where s.adjustment_id = a.id) else '[]'::jsonb end)
                 order by coalesce(a.occurred_at, a.first_reported_at), a.first_reported_at, a.id) as records,
               max(a.last_reported_at) as day,
               count(*) filter (where w.finances and public.payment_adjustment_waits(a)) as waiting
          from public.payment_adjustments a where a.intent_id = i.id and a.workspace_id = i.workspace_id) r
     where i.workspace_id = p_workspace_id
       and case when p_intent_id is not null then i.id = p_intent_id else r.records is not null and (p_all or r.waiting > 0) end
     order by r.day desc nulls last, i.id
     limit case when p_all then 200 end
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.reference,
           -- a customer joined into another record is found, and gets a new invoice, under the one that stays
           'member_id', coalesce((
             with recursive k as (select m.id, m.joined_into from public.members m where m.id = p.member_id
                                  union select n.id, n.joined_into from k join public.members n on n.id = k.joined_into)
             select k.id from k where k.joined_into is null), p.member_id),
           'amount_cents', p.amount_cents, 'currency', coalesce(nullif(p.currency, ''), w.currency_code), 'status', p.status,
           'created_at', p.created_at, 'finances', p.finances, 'records', coalesce(p.records, '[]'::jsonb),
           'choices', case when p.finances and p_intent_id is not null then public.payment_adjustment_choices_v1(p.id) end)
           order by p.day desc nulls last, p.id), '[]'::jsonb)
    from picked p join public.workspaces w on w.id = p.workspace_id;
$function$
