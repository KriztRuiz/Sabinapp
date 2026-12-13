-- Sabinapp L4.6.7I.2BB
-- Restriccion de permisos de la funcion de identidad.
-- Requiere la funcion y el trigger existentes.

BEGIN;

REVOKE EXECUTE
ON FUNCTION public.guard_profile_identity_fields()
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE
ON FUNCTION public.guard_profile_identity_fields()
TO service_role;

DO $$
BEGIN
    IF has_function_privilege(
        'anon',
        'public.guard_profile_identity_fields()',
        'EXECUTE'
    )
    OR has_function_privilege(
        'authenticated',
        'public.guard_profile_identity_fields()',
        'EXECUTE'
    )
    THEN
        RAISE EXCEPTION
            'Persisten permisos no autorizados';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_trigger t
        WHERE t.tgrelid = 'public.profiles'::regclass
          AND t.tgname = 'aa_guard_profile_identity_fields'
          AND t.tgenabled = 'O'
          AND t.tgfoid =
              'public.guard_profile_identity_fields()'::regprocedure
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION
            'El trigger de identidad no esta habilitado';
    END IF;
END;
$$;

COMMIT;
