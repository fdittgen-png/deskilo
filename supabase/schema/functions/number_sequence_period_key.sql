CREATE OR REPLACE FUNCTION public.number_sequence_period_key(p_workspace_id uuid, p_reset text, p_at timestamp with time zone DEFAULT now())
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select case p_reset
    when 'yearly'  then to_char(p_at at time zone coalesce(w.timezone, 'UTC'), 'YYYY')
    when 'monthly' then to_char(p_at at time zone coalesce(w.timezone, 'UTC'), 'YYYY-MM')
    else '' end
  from public.workspaces w where w.id = p_workspace_id;
$function$
