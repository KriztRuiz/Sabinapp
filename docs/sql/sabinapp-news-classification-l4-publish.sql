BEGIN;
CREATE OR REPLACE FUNCTION public.publish_news_candidate_atomic(p_candidate_id uuid, p_content_classification text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_candidate public.news_candidates%ROWTYPE;
    v_news_id uuid;
BEGIN
    -- 1. Autorizar solamente administradores.
    IF auth.uid() IS NULL
       OR NOT COALESCE(public.has_role('admin'), false)
    THEN
        RAISE EXCEPTION
            'No tienes permiso para publicar noticias.'
            USING ERRCODE = '42501';
    END IF;

    -- 2. Validar identificador.
    IF p_candidate_id IS NULL THEN
        RAISE EXCEPTION
            'Falta el identificador del candidato.'
            USING ERRCODE = '22023';
    END IF;

    IF p_content_classification IS NULL OR p_content_classification NOT IN ('general','sensitive') THEN
        RAISE EXCEPTION 'Clasificacion no publicable.' USING ERRCODE = '22023';
    END IF;

    -- 3. Bloquear el candidato hasta terminar la transaccion.
    SELECT *
    INTO v_candidate
    FROM public.news_candidates
    WHERE id = p_candidate_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'No encontramos el candidato de noticia.'
            USING ERRCODE = 'P0002';
    END IF;

    -- 4. Impedir publicar dos veces el mismo candidato.
    IF v_candidate.status = 'published'
       OR v_candidate.published_news_id IS NOT NULL
    THEN
        RAISE EXCEPTION
            'Este candidato ya fue publicado.'
            USING ERRCODE = 'P0001';
    END IF;

    -- 5. Respetar los estados permitidos.
    IF v_candidate.status NOT IN (
        'candidate',
        'needs_review',
        'approved'
    ) THEN
        RAISE EXCEPTION
            'Este candidato no esta disponible para publicacion.'
            USING ERRCODE = 'P0001';
    END IF;

    -- 6. Crear la noticia.
    --
    -- El indice unico existente sobre source_url
    -- impide duplicados incluso entre solicitudes simultaneas.
    INSERT INTO public.local_news (
        title,
        summary,
        source_name,
        source_url,
        published_at,
        is_active,
        expires_at,
        content_classification
    )
    VALUES (
        v_candidate.title,
        v_candidate.summary,
        v_candidate.source_name,
        v_candidate.source_url,
        COALESCE(
            v_candidate.source_published_at,
            pg_catalog.clock_timestamp()
        ),
        true,
        NULL,
        p_content_classification
    )
    ON CONFLICT (source_url)
    DO NOTHING
    RETURNING id INTO v_news_id;

    -- 7. Si ya existe la noticia, marcar el candidato
    -- como duplicado sin crear una segunda noticia.
    IF v_news_id IS NULL THEN
        UPDATE public.news_candidates
        SET
            status = 'duplicate',
            rejection_reason =
                'Ya existe una noticia publica con la misma fuente.'
        WHERE id = p_candidate_id
          AND published_news_id IS NULL
          AND status IN (
              'candidate',
              'needs_review',
              'approved'
          );

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'No se pudo marcar el candidato como duplicado.'
                USING ERRCODE = 'P0001';
        END IF;

        RETURN pg_catalog.jsonb_build_object(
            'ok', false,
            'reason', 'duplicate',
            'candidateId', p_candidate_id
        );
    END IF;

    -- 8. Vincular el candidato con la noticia creada.
    UPDATE public.news_candidates
    SET
        status = 'published',
        published_news_id = v_news_id,
        content_classification = p_content_classification,
        content_warnings = ARRAY[]::text[],
        classified_by = auth.uid(),
        classified_at = now(),
        classification_notes = NULL,
        rejection_reason = NULL
    WHERE id = p_candidate_id
      AND published_news_id IS NULL
      AND status IN (
          'candidate',
          'needs_review',
          'approved'
      );

    -- Si falla esta actualizacion, la excepcion
    -- revierte tambien la insercion en local_news.
    IF NOT FOUND THEN
        RAISE EXCEPTION
            'No se pudo actualizar el candidato publicado.'
            USING ERRCODE = 'P0001';
    END IF;

    -- 9. Devolver los datos que necesita Next.js.
    RETURN pg_catalog.jsonb_build_object(
        'ok', true,
        'candidateId', p_candidate_id,
        'publishedNewsId', v_news_id,
        'title', v_candidate.title,
        'sourceUrl', v_candidate.source_url
    );
END;
$function$
;
REVOKE ALL ON FUNCTION public.publish_news_candidate_atomic(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.publish_news_candidate_atomic(uuid,text) TO authenticated,service_role;
REVOKE EXECUTE ON FUNCTION public.publish_news_candidate_atomic(uuid) FROM PUBLIC,anon,authenticated,service_role;
NOTIFY pgrst,'reload schema';
COMMIT;