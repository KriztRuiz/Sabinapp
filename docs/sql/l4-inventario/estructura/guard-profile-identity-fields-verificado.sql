-- Definicion contrastada con Supabase Beta. Referencia SQL, no ejecutar directamente.
CREATE OR REPLACE FUNCTION public.guard_profile_identity_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$

BEGIN

    -- Las solicitudes normales de usuarios autenticados
    -- no pueden crear perfiles manualmente.
    --
    -- Los perfiles se crean mediante el trigger
    -- on_auth_user_created_create_profile,
    -- ejecutado desde Supabase Auth.

    IF auth.role() = 'authenticated' THEN

        IF TG_OP = 'INSERT' THEN

            RAISE EXCEPTION
                'El perfil debe ser creado mediante Supabase Auth.'
                USING ERRCODE = '42501';

        END IF;

        IF TG_OP = 'UPDATE' THEN

            -- No permitir cambiar el propietario del perfil.

            IF NEW.id IS DISTINCT FROM OLD.id THEN

                RAISE EXCEPTION
                    'No se puede modificar el identificador del perfil.'
                    USING ERRCODE = '42501';

            END IF;

            -- El correo se administra desde Supabase Auth.

            IF NEW.email IS DISTINCT FROM OLD.email THEN

                RAISE EXCEPTION
                    'El correo debe modificarse mediante Supabase Auth.'
                    USING ERRCODE = '42501';

            END IF;

            -- Conservar la fecha original de creacion.

            IF NEW.created_at IS DISTINCT FROM OLD.created_at THEN

                RAISE EXCEPTION
                    'No se puede modificar la fecha de creacion del perfil.'
                    USING ERRCODE = '42501';

            END IF;

        END IF;

    END IF;

    RETURN NEW;

END;

$function$;
