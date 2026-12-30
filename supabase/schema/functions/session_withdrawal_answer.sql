-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_withdrawal_answer(p_n session_withdrawal_notices)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', p_n.id, 'purchase_id', p_n.purchase_id, 'invoice_id', p_n.invoice_id, 'pass', p_n.pass_name,
    'number', i.number, 'member_name', i.member_name, 'seller', w.name, 'statement', p_n.statement,
    'received_at', p_n.received_at, 'until', p_n.until_on, 'state', public.session_withdrawal_state(p_n.id),
    'given_back', (select coalesce(sum(s.given_back), 0) from public.session_withdrawal_steps s where s.notice_id = p_n.id),
    'used', (select coalesce(max(s.used), 0) from public.session_withdrawal_steps s where s.notice_id = p_n.id),
    'credit_number', c.number, 'credit_minor', c.credit_minor, 'currency', i.currency,
    'last_step', l.step, 'reason', l.reason, 'note', coalesce(l.note, ''), 'last_step_at', l.at)
    from public.invoices i join public.workspaces w on w.id = i.workspace_id
    left join lateral (select s.step, s.reason, s.note, coalesce(s.happened_at, s.created_datetime) as at from public.session_withdrawal_steps s
                        where s.notice_id = p_n.id order by s.ord desc limit 1) l on true
    left join lateral (select ci.number, s.credit_minor from public.session_withdrawal_steps s
                         join public.invoices ci on ci.id = s.credit_note_id
                        where s.notice_id = p_n.id order by s.ord desc limit 1) c on true
   where i.id = p_n.invoice_id
$function$
