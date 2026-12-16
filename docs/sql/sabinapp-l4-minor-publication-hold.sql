BEGIN;
CREATE OR REPLACE FUNCTION public.can_publish_my_community_content()
RETURNS boolean
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
 SELECT COALESCE(auth.uid() IS NOT NULL
 AND public.is_profile_complete(auth.uid())
 AND public.is_current_user_adult(),false);
$function$;
REVOKE ALL ON FUNCTION public.can_publish_my_community_content() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_publish_my_community_content() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.has_permission(permission_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_roles ur
        JOIN public.profiles pr
            ON pr.id = ur.user_id
        JOIN public.roles r
            ON r.id = ur.role_id
        JOIN public.role_permissions rp
            ON rp.role_id = r.id
        JOIN public.permissions perm
            ON perm.id = rp.permission_id
        WHERE ur.user_id = auth.uid()
          AND ur.is_active = true
          AND pr.status = 'active'::public.profile_status
          AND perm.key = $1
          AND (
              -- Los adultos conservan sus permisos.
              public.get_my_age_group() = 'adult'
              OR (
                  -- Permisos comunitarios para adolescentes.
                  public.get_my_age_group() = 'minor'
                  AND r.key = 'registered_user'
                  AND (
                      perm.key = 'public.create_reports'
                      OR (
                          perm.key IN ('coupons.receive', 'reviews.create')
                          AND public.can_publish_my_community_content()
                      )
                  )
              )
          )
    );
$function$;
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
    IF public.can_publish_my_community_content() IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'La publicacion comunitaria requiere autorizacion habilitada.'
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
NOTIFY pgrst,'reload schema';
COMMIT;
