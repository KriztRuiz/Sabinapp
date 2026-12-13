-- Sabinapp L4.6.7I.2AV
-- Restriccion definitiva de permisos de businesses.
-- Aplicada en Beta: 2026-12-12.
-- Requiere las RPC y politicas RLS de L4.

BEGIN;

REVOKE ALL PRIVILEGES
ON TABLE public.businesses
FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
    v_columnas text;
BEGIN
    SELECT string_agg(
        quote_ident(attname),
        ', ' ORDER BY attnum
    )
    INTO v_columnas
    FROM pg_attribute
    WHERE attrelid = 'public.businesses'::regclass
      AND attnum > 0
      AND NOT attisdropped;

    EXECUTE format(
        'REVOKE ALL PRIVILEGES (%s)
         ON TABLE public.businesses
         FROM PUBLIC, anon, authenticated',
        v_columnas
    );
END;
$$;

GRANT SELECT (
    id,
    business_type_id,
    category_id,
    name,
    slug,
    short_description,
    long_description,
    status,
    is_published,
    is_adult_content,
    requires_age_verification,
    show_in_home,
    show_in_search,
    show_reviews_publicly,
    show_metrics_publicly,
    starts_at,
    ends_at,
    expires_at,
    published_at
)
ON TABLE public.businesses
TO anon, authenticated;

DO $$
DECLARE
    v_rol text;
    v_permiso text;
    v_publicas text[] := ARRAY[
        'id',
        'business_type_id',
        'category_id',
        'name',
        'slug',
        'short_description',
        'long_description',
        'status',
        'is_published',
        'is_adult_content',
        'requires_age_verification',
        'show_in_home',
        'show_in_search',
        'show_reviews_publicly',
        'show_metrics_publicly',
        'starts_at',
        'ends_at',
        'expires_at',
        'published_at'
    ];
BEGIN

    FOREACH v_rol IN ARRAY
        ARRAY['anon', 'authenticated']
    LOOP

        IF has_table_privilege(
            v_rol,
            'public.businesses',
            'SELECT, INSERT, UPDATE, DELETE, TRUNCATE'
        ) THEN
            RAISE EXCEPTION
                'Permisos generales incorrectos: %', v_rol;
        END IF;

        IF EXISTS (
            SELECT 1
            FROM pg_attribute a
            WHERE a.attrelid =
                'public.businesses'::regclass
              AND a.attnum > 0
              AND NOT a.attisdropped
              AND (
                  has_column_privilege(
                      v_rol, 'public.businesses',
                      a.attname, 'INSERT'
                  )
                  OR has_column_privilege(
                      v_rol, 'public.businesses',
                      a.attname, 'UPDATE'
                  )
                  OR (
                      has_column_privilege(
                          v_rol, 'public.businesses',
                          a.attname, 'SELECT'
                      )
                      IS DISTINCT FROM
                      (a.attname::text = ANY(v_publicas))
                  )
              )
        ) THEN
            RAISE EXCEPTION
                'Permisos de columna incorrectos: %', v_rol;
        END IF;

    END LOOP;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_class
        WHERE oid = 'public.businesses'::regclass
          AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'RLS deshabilitado';
    END IF;

    FOREACH v_permiso IN ARRAY ARRAY[
        'SELECT', 'INSERT', 'UPDATE',
        'DELETE', 'TRUNCATE'
    ]
    LOOP
        IF NOT has_table_privilege(
            'service_role',
            'public.businesses',
            v_permiso
        ) THEN
            RAISE EXCEPTION
                'service_role sin permiso %', v_permiso;
        END IF;
    END LOOP;

    IF NOT has_function_privilege(
        'authenticated',
        'public.get_my_businesses()',
        'EXECUTE'
    )
    OR NOT has_function_privilege(
        'authenticated',
        'public.get_admin_businesses()',
        'EXECUTE'
    )
    OR has_function_privilege(
        'anon',
        'public.get_my_businesses()',
        'EXECUTE'
    )
    OR has_function_privilege(
        'anon',
        'public.get_admin_businesses()',
        'EXECUTE'
    )
    THEN
        RAISE EXCEPTION 'Permisos RPC incorrectos';
    END IF;

END;
$$;

NOTIFY pgrst, 'reload schema';

COMMIT;
