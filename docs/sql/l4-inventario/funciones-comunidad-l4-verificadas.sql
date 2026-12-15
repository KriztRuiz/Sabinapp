-- Instantanea de referencia de funciones y ACL instaladas, 2026-12-14.
-- Requiere tablas, tipos, columnas y dependencias del entorno L4 ya instalados.
-- No es una migracion inicial ni sustituye un respaldo restaurable.
BEGIN;

CREATE OR REPLACE FUNCTION public.detect_community_privacy_risk(p_content text)
 RETURNS text[]
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$

DECLARE
    v_content text := COALESCE(p_content, '');
    v_risks text[] := ARRAY[]::text[];

BEGIN

    -- 1. Correo electronico reconocible.

    IF v_content ~*
        '[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}'
    THEN
        v_risks := array_append(
            v_risks,
            'email'
        );
    END IF;


    -- 2. Telefonos de diez digitos,
    -- con separadores y prefijo mexicano opcional.

    IF v_content ~
        '(^|[^0-9])([+]52[ .-]*)?[(]?[0-9]{3}[)]?[ .-]*[0-9]{3}[ .-]*[0-9]{4}([^0-9]|$)'
    THEN
        v_risks := array_append(
            v_risks,
            'phone'
        );
    END IF;


    -- 3. Enlaces externos reconocibles.

    IF v_content ~*
        '(https?://|www[.]|wa[.]me/|api[.]whatsapp[.]com|chat[.]whatsapp[.]com|t[.]me/|bit[.]ly/|tinyurl[.]com/)'
    THEN
        v_risks := array_append(
            v_risks,
            'external_link'
        );
    END IF;


    -- 4. Caracteres invisibles y controles
    -- de direccion del texto.

    IF v_content ~ (
        '['
        || chr(8203)
        || chr(8204)
        || chr(8205)
        || chr(8234)
        || chr(8235)
        || chr(8236)
        || chr(8237)
        || chr(8238)
        || chr(8288)
        || chr(8294)
        || chr(8295)
        || chr(8296)
        || chr(8297)
        || chr(65279)
        || ']'
    )
    THEN
        v_risks := array_append(
            v_risks,
            'invisible_character'
        );
    END IF;


    RETURN v_risks;

END;

$function$;
ALTER FUNCTION public.detect_community_privacy_risk(p_content text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.detect_community_privacy_risk(p_content text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.detect_community_privacy_risk(p_content text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.detect_community_privacy_risk(p_content text) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.detect_community_privacy_risk(p_content text) TO "service_role";

CREATE OR REPLACE FUNCTION public.guard_community_content_privacy()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE
    v_risks text[];

BEGIN

    -- 1. En actualizaciones, permitir operaciones
    -- que no modifiquen el contenido ni lo restauren.

    IF TG_OP = 'UPDATE' THEN

        IF NEW.comment IS NOT DISTINCT FROM OLD.comment

           AND NOT (
               NEW.status::text = 'published'
               AND OLD.status::text
                   IS DISTINCT FROM 'published'
           )

        THEN
            RETURN NEW;
        END IF;

    END IF;


    -- 2. Analizar el contenido.

    v_risks :=
        public.detect_community_privacy_risk(
            NEW.comment
        );


    -- 3. Bloquear riesgos detectados.

    IF cardinality(v_risks) > 0 THEN

        RAISE EXCEPTION

            'Por privacidad y seguridad, elimina los telefonos, correos, enlaces externos o caracteres invisibles antes de publicar.'

        USING

            ERRCODE = '22023',

            DETAIL = array_to_string(
                v_risks,
                ', '
            );

    END IF;


    RETURN NEW;

END;

$function$;
ALTER FUNCTION public.guard_community_content_privacy() OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.guard_community_content_privacy() FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.guard_community_content_privacy() TO "postgres";

CREATE OR REPLACE FUNCTION public.get_public_business_reviews(p_business_id uuid)
 RETURNS TABLE(id uuid, business_id uuid, rating integer, comment text, created_at timestamp with time zone, updated_at timestamp with time zone, author_name text, is_mine boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT
        r.id,
        r.business_id,
        r.rating,
        r.comment,
        r.created_at,
        r.updated_at,

        COALESCE(
            NULLIF(TRIM(p.username), ''),
            'Usuario local'
        ) AS author_name,

        COALESCE(
            r.user_id = auth.uid(),
            false
        ) AS is_mine

    FROM public.reviews r

    INNER JOIN public.businesses b
        ON b.id = r.business_id

    LEFT JOIN public.profiles p
        ON p.id = r.user_id
       AND p.status = 'active'

    WHERE r.business_id = p_business_id

      AND r.status = 'published'

      AND public.is_public_business_eligible(
          b.id
      )

      AND b.show_reviews_publicly IS TRUE

    ORDER BY r.created_at DESC, r.id DESC;

$function$;
ALTER FUNCTION public.get_public_business_reviews(p_business_id uuid) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_public_business_reviews(p_business_id uuid) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_business_reviews(p_business_id uuid) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_business_reviews(p_business_id uuid) TO "anon";
GRANT EXECUTE ON FUNCTION public.get_public_business_reviews(p_business_id uuid) TO "authenticated";
GRANT EXECUTE ON FUNCTION public.get_public_business_reviews(p_business_id uuid) TO "service_role";

CREATE OR REPLACE FUNCTION public.get_public_news_comments(p_news_ids uuid[])
 RETURNS TABLE(id uuid, news_id uuid, comment text, created_at timestamp with time zone, updated_at timestamp with time zone, author_name text, is_mine boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

    SELECT

        nc.id,

        nc.news_id,

        nc.comment,

        nc.created_at,

        nc.updated_at,

        COALESCE(
            NULLIF(TRIM(p.username), ''),
            'Usuario local'
        ) AS author_name,

        COALESCE(
            nc.user_id = auth.uid(),
            false
        ) AS is_mine

    FROM public.news_comments nc

    INNER JOIN public.local_news n
        ON n.id = nc.news_id

    LEFT JOIN public.profiles p
        ON p.id = nc.user_id
       AND p.status = 'active'

    WHERE nc.news_id = ANY(p_news_ids)

      AND nc.status = 'published'

      AND public.is_public_news_eligible(n.id)

    ORDER BY nc.created_at DESC, nc.id DESC;

$function$;
ALTER FUNCTION public.get_public_news_comments(p_news_ids uuid[]) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_public_news_comments(p_news_ids uuid[]) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_news_comments(p_news_ids uuid[]) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_public_news_comments(p_news_ids uuid[]) TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_public_news_comments(p_news_ids uuid[]) TO "anon";
GRANT EXECUTE ON FUNCTION public.get_public_news_comments(p_news_ids uuid[]) TO "authenticated";

CREATE OR REPLACE FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

    v_comment text;

    v_review_id uuid;

    v_latest_update timestamptz;

    v_remaining_minutes integer;

BEGIN

    -- 1. Identidad y perfil.

    IF v_user_id IS NULL

       OR public.is_profile_complete(v_user_id)
          IS DISTINCT FROM true

       OR public.get_my_age_group()
          NOT IN ('minor', 'adult')

    THEN

        RAISE EXCEPTION
            'Debes iniciar sesion y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Permiso comunitario.

    IF public.has_permission('reviews.create')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para publicar resenas.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Normalizar contenido.

    v_comment := NULLIF(
        trim(p_comment),
        ''
    );


    IF p_rating IS NOT NULL
       AND p_rating NOT BETWEEN 1 AND 5

    THEN

        RAISE EXCEPTION
            'Selecciona una calificacion entre 1 y 5.'

        USING ERRCODE = '22023';

    END IF;


    IF p_rating IS NULL
       AND v_comment IS NULL

    THEN

        RAISE EXCEPTION
            'Agrega una calificacion o un comentario.'

        USING ERRCODE = '22023';

    END IF;


    IF v_comment IS NOT NULL

       AND char_length(v_comment)
           NOT BETWEEN 3 AND 1000

    THEN

        RAISE EXCEPTION
            'El comentario debe tener entre 3 y 1000 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Serializar operaciones del usuario
    -- sobre el mismo negocio.

    PERFORM pg_advisory_xact_lock(

        hashtextextended(

            'business-review:'
            || v_user_id::text
            || ':'
            || p_business_id::text,

            0

        )

    );


    -- 5. Validar negocio.

    PERFORM 1

    FROM public.businesses b

    WHERE b.id = p_business_id

      AND b.slug = p_business_slug

      AND public.is_public_business_eligible(b.id)
          AND b.show_reviews_publicly IS TRUE

    FOR SHARE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Este negocio no esta disponible para resenas.'

        USING ERRCODE = '42501';

    END IF;


    -- 6. Validar titularidad cuando se modifica.

    IF p_review_id IS NOT NULL THEN

        PERFORM 1

        FROM public.reviews r

        WHERE r.id = p_review_id

          AND r.business_id = p_business_id

          AND r.user_id = v_user_id

          AND r.status = 'published'

        FOR UPDATE;


        IF NOT FOUND THEN

            RAISE EXCEPTION
                'No encontramos esa resena para modificar.'

            USING ERRCODE = '42501';

        END IF;

    END IF;


    -- 7. Comprobar intervalo de ocho horas.

    SELECT max(r.updated_at)

    INTO v_latest_update

    FROM public.reviews r

    WHERE r.business_id = p_business_id

      AND r.user_id = v_user_id;


    IF v_latest_update IS NOT NULL

       AND v_latest_update >
           now() - interval '8 hours'

    THEN

        v_remaining_minutes := CEIL(

            EXTRACT(
                EPOCH FROM (
                    v_latest_update
                    + interval '8 hours'
                    - now()
                )
            ) / 60

        )::integer;


        RAISE EXCEPTION
            'Debes esperar % minutos antes de publicar o modificar otra resena.',
            v_remaining_minutes

        USING ERRCODE = 'P0001';

    END IF;


    -- 8. Crear o modificar.

    IF p_review_id IS NULL THEN

        INSERT INTO public.reviews (

            business_id,

            user_id,

            rating,

            comment,

            status

        )

        VALUES (

            p_business_id,

            v_user_id,

            p_rating,

            v_comment,

            'published'

        )

        RETURNING id INTO v_review_id;


    ELSE

        UPDATE public.reviews r

        SET

            rating = p_rating,

            comment = v_comment,

            updated_at = now()

        WHERE r.id = p_review_id

          AND r.business_id = p_business_id

          AND r.user_id = v_user_id

          AND r.status = 'published'

        RETURNING r.id INTO v_review_id;


        IF NOT FOUND THEN

            RAISE EXCEPTION
                'No se pudo modificar la resena.'

            USING ERRCODE = '42501';

        END IF;

    END IF;


    RETURN v_review_id;

END;

$function$;
ALTER FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text) TO "service_role";
GRANT EXECUTE ON FUNCTION public.save_my_business_review(p_business_id uuid, p_business_slug text, p_review_id uuid, p_rating integer, p_comment text) TO "authenticated";

CREATE OR REPLACE FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

    v_comment text;

    v_comment_id uuid;

BEGIN

    -- 1. Identidad, edad y perfil.

    IF v_user_id IS NULL

       OR public.is_profile_complete(v_user_id)
          IS DISTINCT FROM true

       OR public.get_my_age_group()
          NOT IN ('minor', 'adult')

    THEN

        RAISE EXCEPTION
            'Debes iniciar sesion y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Validar contenido.

    v_comment := NULLIF(
        trim(p_comment),
        ''
    );


    IF v_comment IS NULL

       OR char_length(v_comment)
          NOT BETWEEN 3 AND 1000

    THEN

        RAISE EXCEPTION
            'El comentario debe tener entre 3 y 1000 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- 3. Utilizar el mismo bloqueo que
    -- normalize_news_comment_before_save().

    PERFORM pg_advisory_xact_lock(

        hashtextextended(
            v_user_id::text,
            0
        )

    );


    -- 4. Validar noticia.

    PERFORM 1

    FROM public.local_news n

    WHERE n.id = p_news_id

      AND public.is_public_news_eligible(n.id)

    FOR SHARE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'Esta noticia no esta disponible para comentarios.'

        USING ERRCODE = '42501';

    END IF;


    -- 5. Intervalo global de 30 segundos.

    IF EXISTS (

        SELECT 1

        FROM public.news_comments nc

        WHERE nc.user_id = v_user_id

          AND nc.created_at >
              now() - interval '30 seconds'

    ) THEN

        RAISE EXCEPTION
            'Espera 30 segundos antes de publicar otro comentario.'

        USING ERRCODE = 'P0001';

    END IF;


    -- 6. Crear comentario.

    INSERT INTO public.news_comments (

        news_id,

        user_id,

        comment,

        status

    )

    VALUES (

        p_news_id,

        v_user_id,

        v_comment,

        'published'

    )

    RETURNING id INTO v_comment_id;


    RETURN v_comment_id;

END;

$function$;
ALTER FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text) TO "service_role";
GRANT EXECUTE ON FUNCTION public.create_my_news_comment(p_news_id uuid, p_comment text) TO "authenticated";

CREATE OR REPLACE FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

    v_reported_user_id uuid;

    v_description text;

    v_report_id uuid;

BEGIN

    -- 1. Identidad y perfil.

    IF v_user_id IS NULL

       OR public.is_profile_complete(v_user_id)
          IS DISTINCT FROM true

       OR public.get_my_age_group()
          NOT IN ('minor', 'adult')

    THEN

        RAISE EXCEPTION
            'Debes iniciar sesion y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Permiso comunitario.

    IF public.has_permission('public.create_reports')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para enviar reportes.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar parametros.

    IF p_target_type IS NULL

       OR p_target_type NOT IN (
           'review',
           'news_comment'
       )

       OR p_target_id IS NULL

       OR p_parent_id IS NULL

    THEN

        RAISE EXCEPTION
            'El contenido reportado no es valido.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Validar motivo.

    IF p_reason IS NULL

       OR p_reason NOT IN (

           'incorrect_information',
           'suspicious_content',
           'inappropriate_content',
           'technical_problem',
           'other'

       )

    THEN

        RAISE EXCEPTION
            'Selecciona un motivo valido.'

        USING ERRCODE = '22023';

    END IF;


    -- 5. Validar descripcion.

    v_description := NULLIF(
        trim(p_description),
        ''
    );


    IF v_description IS NULL

       OR char_length(v_description)
          NOT BETWEEN 10 AND 1000

    THEN

        RAISE EXCEPTION
            'La descripcion debe tener entre 10 y 1000 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- 6. Serializar reportes del mismo usuario
    -- sobre el mismo contenido.

    PERFORM pg_advisory_xact_lock(

        hashtextextended(

            'community-report:'
            || v_user_id::text
            || ':'
            || p_target_type
            || ':'
            || p_target_id::text,

            0

        )

    );


    -- 7. Reportar una resena.

    IF p_target_type = 'review' THEN

        SELECT r.user_id

        INTO v_reported_user_id

        FROM public.reviews r

        JOIN public.businesses b
            ON b.id = r.business_id

        WHERE r.id = p_target_id

          AND r.business_id = p_parent_id

          AND r.status = 'published'

          AND public.is_public_business_eligible(b.id)
          AND b.show_reviews_publicly IS TRUE

        FOR SHARE OF r, b;


        IF NOT FOUND THEN

            RAISE EXCEPTION
                'La resena no esta disponible para reportes.'

            USING ERRCODE = '42501';

        END IF;


        IF v_reported_user_id = v_user_id THEN

            RAISE EXCEPTION
                'No puedes reportar tu propia resena.'

            USING ERRCODE = '22023';

        END IF;


        IF EXISTS (

            SELECT 1

            FROM public.reports rp

            WHERE rp.reporter_id = v_user_id

              AND rp.target_type = 'review'

              AND rp.review_id = p_target_id

              AND rp.status IN (
                  'new',
                  'in_review'
              )

        ) THEN

            RAISE EXCEPTION
                'Ya tienes un reporte activo sobre esta resena.'

            USING ERRCODE = '23505';

        END IF;


        INSERT INTO public.reports (

            reporter_id,
            target_type,
            business_id,
            review_id,
            reported_user_id,
            reason,
            title,
            description,
            status

        )

        VALUES (

            v_user_id,
            'review',
            p_parent_id,
            p_target_id,
            v_reported_user_id,
            p_reason::public.report_reason,
            'Reporte de resena',
            v_description,
            'new'

        )

        RETURNING id INTO v_report_id;


    -- 8. Reportar comentario de noticia.

    ELSE

        SELECT nc.user_id

        INTO v_reported_user_id

        FROM public.news_comments nc

        JOIN public.local_news n
            ON n.id = nc.news_id

        WHERE nc.id = p_target_id

          AND nc.news_id = p_parent_id

          AND nc.status = 'published'

          AND public.is_public_news_eligible(n.id)

        FOR SHARE OF nc, n;


        IF NOT FOUND THEN

            RAISE EXCEPTION
                'El comentario no esta disponible para reportes.'

            USING ERRCODE = '42501';

        END IF;


        IF v_reported_user_id = v_user_id THEN

            RAISE EXCEPTION
                'No puedes reportar tu propio comentario.'

            USING ERRCODE = '22023';

        END IF;


        IF EXISTS (

            SELECT 1

            FROM public.reports rp

            WHERE rp.reporter_id = v_user_id

              AND rp.target_type = 'news_comment'

              AND rp.news_comment_id = p_target_id

              AND rp.status IN (
                  'new',
                  'in_review'
              )

        ) THEN

            RAISE EXCEPTION
                'Ya tienes un reporte activo sobre este comentario.'

            USING ERRCODE = '23505';

        END IF;


        INSERT INTO public.reports (

            reporter_id,
            target_type,
            news_comment_id,
            reported_user_id,
            reason,
            title,
            description,
            status

        )

        VALUES (

            v_user_id,
            'news_comment',
            p_target_id,
            v_reported_user_id,
            p_reason::public.report_reason,
            'Reporte de comentario en noticia',
            v_description,
            'new'

        )

        RETURNING id INTO v_report_id;

    END IF;


    RETURN v_report_id;

END;

$function$;
ALTER FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text) TO "service_role";
GRANT EXECUTE ON FUNCTION public.create_my_community_report(p_target_type text, p_target_id uuid, p_parent_id uuid, p_reason text, p_description text) TO "authenticated";

CREATE OR REPLACE FUNCTION public.get_my_community_reports()
 RETURNS TABLE(id uuid, target_type text, business_id uuid, contact_method_id uuid, media_id uuid, item_id uuid, reason text, title text, description text, reporter_contact text, status text, reviewed_at timestamp with time zone, created_at timestamp with time zone, updated_at timestamp with time zone, review_id uuid, news_comment_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

BEGIN

    -- 1. Comprobar identidad y perfil.

    IF v_user_id IS NULL

       OR public.is_profile_complete(v_user_id)
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'Debes iniciar sesion y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Permitir adultos y adolescentes.

    IF COALESCE(
        public.get_my_age_group()::text,
        'unknown'
    ) NOT IN ('minor', 'adult')

    THEN

        RAISE EXCEPTION
            'Tu cuenta no tiene acceso a esta operacion.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Devolver exclusivamente reportes propios.

    RETURN QUERY

    SELECT

        r.id,

        r.target_type::text,

        r.business_id,

        r.contact_method_id,

        r.media_id,

        r.item_id,

        r.reason::text,

        r.title,

        r.description,

        r.reporter_contact,

        r.status::text,

        r.reviewed_at,

        r.created_at,

        r.updated_at,

        r.review_id,

        r.news_comment_id

    FROM public.reports r

    WHERE r.reporter_id = v_user_id

    ORDER BY r.created_at DESC, r.id DESC;

END;

$function$;
ALTER FUNCTION public.get_my_community_reports() OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_my_community_reports() FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_my_community_reports() TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_my_community_reports() TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_my_community_reports() TO "authenticated";

CREATE OR REPLACE FUNCTION public.get_admin_community_reports(p_target_type text)
 RETURNS TABLE(id uuid, status text, target_type text, reason text, title text, description text, business_id uuid, review_id uuid, news_comment_id uuid, reporter_id uuid, reported_user_id uuid, created_at timestamp with time zone, reviewed_at timestamp with time zone, admin_notes text, business jsonb, review jsonb, news_comment jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    -- 1. Validar identidad, edad y perfil.

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
          IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes acceso a esta operacion administrativa.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Validar permiso administrativo.

    IF public.has_permission('admin.manage_reports')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para administrar reportes.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar tipo de contenido.

    IF p_target_type IS NULL

       OR p_target_type NOT IN (

           'review',
           'news_comment'

       )

    THEN

        RAISE EXCEPTION
            'Tipo de reporte no valido.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Consultar reportes y relaciones.

    RETURN QUERY

    SELECT

        rp.id,

        rp.status::text,

        rp.target_type::text,

        rp.reason::text,

        rp.title,

        rp.description,

        rp.business_id,

        rp.review_id,

        rp.news_comment_id,

        rp.reporter_id,

        rp.reported_user_id,

        rp.created_at,

        rp.reviewed_at,

        rp.admin_notes,


        -- Informacion del negocio.

        CASE

            WHEN b.id IS NOT NULL THEN

                jsonb_build_object(

                    'name', b.name,

                    'slug', b.slug

                )

            ELSE NULL::jsonb

        END AS business,


        -- Informacion de la resena.

        CASE

            WHEN r.id IS NOT NULL THEN

                jsonb_build_object(

                    'rating', r.rating,

                    'comment', r.comment,

                    'status', r.status::text,

                    'hidden_reason', r.hidden_reason,

                    'created_at', r.created_at,

                    'updated_at', r.updated_at

                )

            ELSE NULL::jsonb

        END AS review,


        -- Informacion del comentario.

        CASE

            WHEN nc.id IS NOT NULL THEN

                jsonb_build_object(

                    'id', nc.id,

                    'news_id', nc.news_id,

                    'comment', nc.comment,

                    'status', nc.status::text,

                    'hidden_reason', nc.hidden_reason,

                    'created_at', nc.created_at,

                    'updated_at', nc.updated_at,


                    'news',

                    CASE

                        WHEN n.id IS NOT NULL THEN

                            jsonb_build_object(

                                'id', n.id,

                                'title', n.title

                            )

                        ELSE NULL::jsonb

                    END

                )

            ELSE NULL::jsonb

        END AS news_comment


    FROM public.reports rp


    LEFT JOIN public.businesses b

        ON b.id = rp.business_id


    LEFT JOIN public.reviews r

        ON r.id = rp.review_id


    LEFT JOIN public.news_comments nc

        ON nc.id = rp.news_comment_id


    LEFT JOIN public.local_news n

        ON n.id = nc.news_id


    WHERE rp.target_type::text = p_target_type


    ORDER BY rp.created_at DESC, rp.id DESC

    LIMIT 50;

END;

$function$;
ALTER FUNCTION public.get_admin_community_reports(p_target_type text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_admin_community_reports(p_target_type text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_community_reports(p_target_type text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_community_reports(p_target_type text) TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_admin_community_reports(p_target_type text) TO "authenticated";

CREATE OR REPLACE FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_user_id uuid := auth.uid();

    v_report public.reports%ROWTYPE;

    v_new_status public.report_status;

    v_notes text;

    v_content_id uuid;

    v_report_id uuid;

BEGIN

    -- 1. Identidad, edad y perfil.

    IF v_user_id IS NULL

       OR public.is_current_user_adult()
          IS DISTINCT FROM true

       OR public.is_profile_complete(v_user_id)
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes acceso a esta operacion administrativa.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Permiso administrativo.

    IF public.has_permission('admin.manage_reports')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para administrar reportes.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar parametros.

    IF p_report_id IS NULL

       OR p_target_type IS NULL

       OR p_target_type NOT IN (
           'review',
           'news_comment'
       )

       OR p_action IS NULL

       OR p_action NOT IN (

           'mark_in_review',
           'resolve',
           'reject',
           'close',
           'hide_content'

       )

    THEN

        RAISE EXCEPTION
            'Operacion administrativa no valida.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Normalizar notas.

    v_notes := NULLIF(trim(p_notes), '');


    IF v_notes IS NOT NULL
       AND char_length(v_notes) > 1000

    THEN

        RAISE EXCEPTION
            'Las notas administrativas no pueden superar 1000 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- 5. Bloquear reporte.

    SELECT rp.*

    INTO v_report

    FROM public.reports rp

    WHERE rp.id = p_report_id

      AND rp.target_type::text = p_target_type

    FOR UPDATE;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'No encontramos el reporte solicitado.'

        USING ERRCODE = '22023';

    END IF;


    IF v_report.status NOT IN (
        'new',
        'in_review'
    )

    THEN

        RAISE EXCEPTION
            'El reporte ya fue finalizado.'

        USING ERRCODE = '22023';

    END IF;


    -- 6. Determinar nuevo estado.

    CASE p_action

        WHEN 'mark_in_review' THEN

            IF v_report.status <> 'new' THEN

                RAISE EXCEPTION
                    'El reporte ya se encuentra en revision.'

                USING ERRCODE = '22023';

            END IF;

            v_new_status := 'in_review';


        WHEN 'resolve' THEN
            v_new_status := 'resolved';

        WHEN 'reject' THEN
            v_new_status := 'rejected';

        WHEN 'close' THEN
            v_new_status := 'closed';

        WHEN 'hide_content' THEN
            v_new_status := 'resolved';

    END CASE;


    -- 7. Ocultar contenido.

    IF p_action = 'hide_content' THEN

        IF v_notes IS NULL

           OR char_length(v_notes)
              NOT BETWEEN 10 AND 1000

        THEN

            RAISE EXCEPTION
                'El motivo de ocultamiento debe tener entre 10 y 1000 caracteres.'

            USING ERRCODE = '22023';

        END IF;


        IF p_target_type = 'review' THEN

            UPDATE public.reviews r

            SET

                status = 'hidden',

                hidden_reason = v_notes,

                moderated_by = v_user_id,

                moderated_at = now(),

                updated_at = now()

            WHERE r.id = v_report.review_id

              AND r.business_id = v_report.business_id

              AND r.status = 'published'

            RETURNING r.id INTO v_content_id;


            IF NOT FOUND THEN

                RAISE EXCEPTION
                    'La resena ya no esta publicada o no esta disponible.'

                USING ERRCODE = '22023';

            END IF;


        ELSE

            UPDATE public.news_comments nc

            SET

                status = 'hidden',

                hidden_reason = v_notes,

                moderated_by = v_user_id,

                moderated_at = now(),

                updated_at = now()

            WHERE nc.id = v_report.news_comment_id

              AND nc.status = 'published'

            RETURNING nc.id INTO v_content_id;


            IF NOT FOUND THEN

                RAISE EXCEPTION
                    'El comentario ya no esta publicado o no esta disponible.'

                USING ERRCODE = '22023';

            END IF;

        END IF;

    END IF;


    -- 8. Actualizar reporte y registrar accion exacta.

    UPDATE public.reports rp

    SET

        status = v_new_status,

        reviewed_by = v_user_id,

        reviewed_at = now(),

        last_moderation_action = p_action,

        admin_notes = CASE

            WHEN p_action = 'mark_in_review'
            THEN rp.admin_notes

            ELSE v_notes

        END,

        updated_at = now()

    WHERE rp.id = v_report.id

      AND rp.status = v_report.status

    RETURNING rp.id INTO v_report_id;


    IF NOT FOUND THEN

        RAISE EXCEPTION
            'No se pudo actualizar el reporte.'

        USING ERRCODE = '40001';

    END IF;


    RETURN v_report_id;

END;

$function$;
ALTER FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text) TO "postgres";
GRANT EXECUTE ON FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text) TO "service_role";
GRANT EXECUTE ON FUNCTION public.admin_manage_community_report(p_report_id uuid, p_target_type text, p_action text, p_notes text) TO "authenticated";

CREATE OR REPLACE FUNCTION public.audit_community_report_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

DECLARE

    v_actor_id uuid := auth.uid();

    v_action text;

    v_notes text;

BEGIN

    -- 1. Exclusivamente reportes comunitarios.

    IF NEW.target_type NOT IN (
        'review',
        'news_comment'
    )

    THEN

        RETURN NEW;

    END IF;


    -- 2. Ignorar operaciones sin transicion.

    IF NEW.status IS NOT DISTINCT FROM OLD.status

    THEN

        RETURN NEW;

    END IF;


    -- 3. Validar identidad administrativa.

    IF v_actor_id IS NOT NULL THEN

        IF public.is_current_user_adult()
           IS DISTINCT FROM true

           OR public.is_profile_complete(v_actor_id)
              IS DISTINCT FROM true

           OR public.has_permission('admin.manage_reports')
              IS DISTINCT FROM true

        THEN

            RAISE EXCEPTION
                'No tienes permiso para modificar el estado del reporte.'

            USING ERRCODE = '42501';

        END IF;

    ELSE

        IF COALESCE(auth.role(), '') <> 'service_role'

           AND NOT (

               session_user = 'postgres'

               AND COALESCE(auth.role(), '')
                   NOT IN ('anon', 'authenticated')

           )

        THEN

            RAISE EXCEPTION
                'Operacion administrativa no autorizada.'

            USING ERRCODE = '42501';

        END IF;

    END IF;


    -- 4. Identificar accion por defecto.

    v_action := CASE NEW.status

        WHEN 'in_review' THEN 'mark_in_review'

        WHEN 'resolved' THEN 'resolve'

        WHEN 'rejected' THEN 'reject'

        WHEN 'closed' THEN 'close'

        ELSE 'status_changed'

    END;


    -- 5. Utilizar la accion explicita solamente
    -- cuando fue modificada en esta operacion.

    IF NEW.last_moderation_action IS NOT NULL

       AND NEW.last_moderation_action
           IS DISTINCT FROM
           OLD.last_moderation_action

    THEN

        -- Comprobar coherencia de accion y estado.

        IF NOT (

            (
                NEW.last_moderation_action = 'mark_in_review'
                AND OLD.status = 'new'
                AND NEW.status = 'in_review'
            )

            OR

            (
                NEW.last_moderation_action IN (
                    'resolve',
                    'hide_content'
                )

                AND OLD.status IN (
                    'new',
                    'in_review'
                )

                AND NEW.status = 'resolved'
            )

            OR

            (
                NEW.last_moderation_action = 'reject'

                AND OLD.status IN (
                    'new',
                    'in_review'
                )

                AND NEW.status = 'rejected'
            )

            OR

            (
                NEW.last_moderation_action = 'close'

                AND OLD.status IN (
                    'new',
                    'in_review'
                )

                AND NEW.status = 'closed'
            )

        )

        THEN

            RAISE EXCEPTION
                'La accion administrativa no coincide con la transicion.'

            USING ERRCODE = '22023';

        END IF;


        v_action := NEW.last_moderation_action;

    END IF;


    -- 6. Normalizar notas.

    IF v_action = 'mark_in_review' THEN

        v_notes := NULL;

    ELSE

        v_notes := NULLIF(
            trim(NEW.admin_notes),
            ''
        );

    END IF;


    IF v_notes IS NOT NULL

       AND char_length(v_notes) > 1000

    THEN

        RAISE EXCEPTION
            'Las notas administrativas no pueden superar 1000 caracteres.'

        USING ERRCODE = '22023';

    END IF;


    -- 7. Validar justificacion de ocultamiento.

    IF v_action = 'hide_content'

       AND (

           v_notes IS NULL

           OR char_length(v_notes)
               NOT BETWEEN 10 AND 1000

       )

    THEN

        RAISE EXCEPTION
            'El ocultamiento requiere una justificacion valida.'

        USING ERRCODE = '22023';

    END IF;


    -- 8. Registrar evento.

    INSERT INTO public.community_moderation_logs (

        report_id,

        actor_id,

        target_type,

        action,

        previous_status,

        new_status,

        notes,

        created_at

    )

    VALUES (

        NEW.id,

        v_actor_id,

        NEW.target_type,

        v_action,

        OLD.status,

        NEW.status,

        v_notes,

        now()

    );


    RETURN NEW;

END;

$function$;
ALTER FUNCTION public.audit_community_report_status_change() OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.audit_community_report_status_change() FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.audit_community_report_status_change() TO "postgres";

CREATE OR REPLACE FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, report_id uuid, actor_id uuid, actor_name text, target_type text, action text, previous_status text, new_status text, notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    -- 1. Validar identidad, edad y perfil.

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
          IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes acceso a esta operacion administrativa.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Validar permiso administrativo.

    IF public.has_permission('admin.manage_reports')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para consultar la bitacora.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar paginacion.

    IF p_limit IS NULL

       OR p_limit NOT BETWEEN 1 AND 100

       OR p_offset IS NULL

       OR p_offset NOT BETWEEN 0 AND 10000

    THEN

        RAISE EXCEPTION
            'Los parametros de paginacion no son validos.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Consultar historial administrativo.

    RETURN QUERY

    SELECT

        l.id,

        l.report_id,

        l.actor_id,

        CASE

            WHEN l.actor_id IS NULL THEN
                'Responsable no disponible'

            ELSE COALESCE(

                NULLIF(trim(p.username), ''),

                'Administrador sin alias'

            )

        END AS actor_name,

        l.target_type::text,

        l.action,

        l.previous_status::text,

        l.new_status::text,

        l.notes,

        l.created_at

    FROM public.community_moderation_logs l

    LEFT JOIN public.profiles p
        ON p.id = l.actor_id

    WHERE (

        p_report_id IS NULL

        OR l.report_id = p_report_id

    )

    ORDER BY l.created_at DESC, l.id DESC

    LIMIT p_limit

    OFFSET p_offset;

END;

$function$;
ALTER FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid, p_limit integer, p_offset integer) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid, p_limit integer, p_offset integer) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid, p_limit integer, p_offset integer) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid, p_limit integer, p_offset integer) TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_admin_community_moderation_logs(p_report_id uuid, p_limit integer, p_offset integer) TO "authenticated";

CREATE OR REPLACE FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, business_id uuid, action text, message text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    -- 1. Validar identidad, edad y perfil.

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
          IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad y completar tu perfil.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Validar titularidad del negocio.

    IF p_business_id IS NULL

       OR public.is_business_owner(p_business_id)
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes acceso al historial de este negocio.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar paginacion.

    IF p_limit IS NULL

       OR p_limit NOT BETWEEN 1 AND 100

       OR p_offset IS NULL

       OR p_offset NOT BETWEEN 0 AND 10000

    THEN

        RAISE EXCEPTION
            'Los parametros de paginacion no son validos.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Consultar exclusivamente el historial propio.

    RETURN QUERY

    SELECT

        l.id,

        l.business_id,

        l.action::text,

        CASE l.action::text

            WHEN 'submitted' THEN
                'Negocio enviado a revisión.'

            WHEN 'approved' THEN
                'Negocio aprobado.'

            WHEN 'rejected' THEN
                'Solicitud de aprobación rechazada.'

            WHEN 'changes_requested' THEN
                'Se solicitaron cambios en el negocio.'

            WHEN 'published' THEN
                'Negocio publicado.'

            WHEN 'hidden' THEN
                'Negocio retirado de la vista pública.'

            WHEN 'suspended' THEN
                'Negocio suspendido.'

            WHEN 'unsuspended' THEN
                'Suspensión levantada.'

            WHEN 'archived' THEN
                'Negocio archivado.'

            WHEN 'expired' THEN
                'Vigencia del negocio finalizada.'

            WHEN 'extended' THEN
                'Vigencia del negocio actualizada.'

            WHEN 'restored' THEN
                'Publicación restaurada.'

            WHEN 'sent_to_review' THEN
                'Negocio enviado nuevamente a revisión.'

            ELSE
                'Actualización administrativa del negocio.'

        END AS message,

        l.created_at

    FROM public.business_review_logs l

    WHERE l.business_id = p_business_id

    ORDER BY l.created_at DESC, l.id DESC

    LIMIT p_limit

    OFFSET p_offset;

END;

$function$;
ALTER FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_my_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "authenticated";

CREATE OR REPLACE FUNCTION public.get_admin_business_review_logs(p_business_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, business_id uuid, business_name text, actor_id uuid, actor_name text, action text, notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$

BEGIN

    -- 1. Validar identidad, edad y perfil.

    IF auth.uid() IS NULL

       OR public.is_current_user_adult()
          IS DISTINCT FROM true

       OR public.is_profile_complete(auth.uid())
          IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes acceso a esta operacion administrativa.'

        USING ERRCODE = '42501';

    END IF;


    -- 2. Validar permiso de moderacion comercial.

    IF public.has_permission('admin.review_businesses')
       IS DISTINCT FROM true

    THEN

        RAISE EXCEPTION
            'No tienes permiso para consultar el historial comercial.'

        USING ERRCODE = '42501';

    END IF;


    -- 3. Validar paginacion.

    IF p_limit IS NULL

       OR p_limit NOT BETWEEN 1 AND 100

       OR p_offset IS NULL

       OR p_offset NOT BETWEEN 0 AND 10000

    THEN

        RAISE EXCEPTION
            'Los parametros de paginacion no son validos.'

        USING ERRCODE = '22023';

    END IF;


    -- 4. Consultar historial comercial.

    RETURN QUERY

    SELECT

        l.id,

        l.business_id,

        COALESCE(

            b.name::text,

            'Negocio no disponible'

        ) AS business_name,

        l.actor_id,

        CASE

            WHEN l.actor_id IS NULL THEN

                'Responsable no disponible'

            ELSE COALESCE(

                NULLIF(trim(p.username), ''),

                'Usuario sin alias'

            )

        END AS actor_name,

        l.action::text,

        l.notes::text,

        l.created_at

    FROM public.business_review_logs l

    LEFT JOIN public.businesses b

        ON b.id = l.business_id

    LEFT JOIN public.profiles p

        ON p.id = l.actor_id

    WHERE (

        p_business_id IS NULL

        OR l.business_id = p_business_id

    )

    ORDER BY l.created_at DESC, l.id DESC

    LIMIT p_limit

    OFFSET p_offset;

END;

$function$;
ALTER FUNCTION public.get_admin_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) OWNER TO "postgres";
REVOKE ALL ON FUNCTION public.get_admin_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) FROM PUBLIC, "anon", "authenticated", "service_role", "supabase_auth_admin", "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "postgres";
GRANT EXECUTE ON FUNCTION public.get_admin_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "service_role";
GRANT EXECUTE ON FUNCTION public.get_admin_business_review_logs(p_business_id uuid, p_limit integer, p_offset integer) TO "authenticated";

COMMIT;
