CREATE OR REPLACE FUNCTION public.book_period_json(p book_periods)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', p.id, 'period_from', p.period_from, 'period_to', p.period_to,
    'reason', p.reason, 'closed_at', p.closed_at, 'reopened_at', p.reopened_at,
    'reopen_reason', p.reopen_reason);
$function$
