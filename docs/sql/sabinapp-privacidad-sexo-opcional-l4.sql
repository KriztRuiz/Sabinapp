-- L4.5: sexo opcional; conserva las protecciones vigentes.
-- Ejecutar primero en el proyecto beta. No modifica registros existentes.
BEGIN;

DO $migration$
DECLARE
    v_sync text;
    v_auth text;
    v_sync_pattern text := $re$and[[:space:]]+new\.sex[[:space:]]+in[[:space:]]*\([[:space:]]*'male'[[:space:]]*,[[:space:]]*'female'[[:space:]]*,[[:space:]]*'prefer_not_to_say'[[:space:]]*\)$re$;
    v_auth_pattern text := $re$and[[:space:]]+incoming_sex[[:space:]]+is[[:space:]]+not[[:space:]]+null$re$;
    v_count integer;
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'profiles'
          AND column_name = 'sex' AND is_nullable = 'YES'
    ) THEN
        RAISE EXCEPTION 'La columna sex no admite NULL o no existe.';
    END IF;

    v_sync := pg_get_functiondef(
        'public.sync_profile_is_adult_verified()'::regprocedure
    );
    v_auth := pg_get_functiondef(
        'public.handle_new_auth_user()'::regprocedure
    );

    SELECT count(*) INTO v_count
    FROM regexp_matches(v_sync, v_sync_pattern, 'gi');
    IF v_count > 1 THEN
        RAISE EXCEPTION 'Definición inesperada de sync_profile_is_adult_verified.';
    ELSIF v_count = 1 THEN
        v_sync := regexp_replace(v_sync, v_sync_pattern, '', 'i');
    END IF;
    IF v_sync ~* $re$new\.sex$re$ OR
       regexp_replace(lower(v_sync), '[[:space:]]+', '', 'g')
       NOT LIKE '%andnew.birthdateisnotnullandnew.privacy_accepted_atisnotnull%' THEN
        RAISE EXCEPTION 'No se pudo verificar la condición de completitud de profiles.';
    END IF;

    SELECT count(*) INTO v_count
    FROM regexp_matches(v_auth, v_auth_pattern, 'gi');
    IF v_count > 1 THEN
        RAISE EXCEPTION 'Definición inesperada de handle_new_auth_user.';
    ELSIF v_count = 1 THEN
        v_auth := regexp_replace(v_auth, v_auth_pattern, '', 'i');
    END IF;
    IF regexp_replace(lower(v_auth), '[[:space:]]+', '', 'g')
       NOT LIKE '%whenincoming_full_nameisnotnullandincoming_birthdateisnotnullandincoming_privacy_accepted_atisnotnull%' THEN
        RAISE EXCEPTION 'No se pudo verificar la condición de completitud de Auth.';
    END IF;

    EXECUTE v_sync;
    EXECUTE v_auth;
END;
$migration$;

COMMIT;

SELECT
    NOT (pg_get_functiondef(
        'public.sync_profile_is_adult_verified()'::regprocedure
    ) ~* $re$new\.sex$re$) AS sexo_opcional_profiles,
    NOT (pg_get_functiondef(
        'public.handle_new_auth_user()'::regprocedure
    ) ~* $re$and[[:space:]]+incoming_sex[[:space:]]+is[[:space:]]+not[[:space:]]+null$re$)
        AS sexo_opcional_auth,
    (SELECT is_nullable = 'YES'
     FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'profiles'
       AND column_name = 'sex') AS columna_admite_null;
