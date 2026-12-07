-- L4.5: eliminar la dependencia de sexo en la comprobacion RLS.
-- Conserva la comprobacion de titularidad, estado y aceptacion.
BEGIN;

CREATE OR REPLACE FUNCTION public.is_profile_complete(target_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT COALESCE(
    target_user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.profiles AS p
      WHERE p.id = target_user_id
        AND p.status = 'active'::public.profile_status
        AND NULLIF(TRIM(p.full_name), '') IS NOT NULL
        AND p.birthdate IS NOT NULL
        AND p.privacy_accepted_at IS NOT NULL
        AND p.profile_completed_at IS NOT NULL
    ),
    false
  );
$function$;

COMMIT;

SELECT
    pg_get_functiondef('public.is_profile_complete(uuid)'::regprocedure)
      !~* 'p[.]sex' AS sexo_opcional_rls,
    position('target_user_id = auth.uid()' in
      pg_get_functiondef('public.is_profile_complete(uuid)'::regprocedure))
      > 0 AS titularidad_conservada;
