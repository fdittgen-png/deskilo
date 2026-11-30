CREATE OR REPLACE FUNCTION public.template_search_fold(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select translate(lower(coalesce(p_text, '')),
    'àáâäãçèéêëìíîïñòóôöõùúûüýÿ', 'aaaaaceeeeiiiinooooouuuuyy');
$function$
