BEGIN;
-- Archive contains only events removed from operational tables by a FUTURE atomic transfer.
-- No transfer, deletion, cron or personal tracking is enabled by this migration.
CREATE SCHEMA sabinapp_metrics;
REVOKE ALL ON SCHEMA sabinapp_metrics FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE sabinapp_metrics.ad_monthly_archive (
 month_start date NOT NULL CHECK (extract(day FROM month_start)=1),
 campaign_id uuid NOT NULL,
 asset_id uuid,
 event_kind text NOT NULL CHECK (event_kind IN ('appearance','asset','click')),
 event_count bigint NOT NULL CHECK (event_count>0),
 CHECK (event_kind<>'appearance' OR asset_id IS NULL),
 UNIQUE NULLS NOT DISTINCT (month_start,campaign_id,asset_id,event_kind)
);
ALTER TABLE sabinapp_metrics.ad_monthly_archive ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON sabinapp_metrics.ad_monthly_archive FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX ad_monthly_archive_campaign_idx ON sabinapp_metrics.ad_monthly_archive(campaign_id,event_kind,asset_id);
CREATE VIEW sabinapp_metrics.ad_impression_counts WITH (security_invoker=true) AS
 SELECT i.campaign_id,i.asset_id,i.impression_kind,1::bigint AS event_count
 FROM public.ad_impressions i
 UNION ALL
 SELECT a.campaign_id,a.asset_id,a.event_kind,a.event_count
 FROM sabinapp_metrics.ad_monthly_archive a WHERE a.event_kind IN ('appearance','asset');
CREATE VIEW sabinapp_metrics.ad_click_counts WITH (security_invoker=true) AS
 SELECT c.campaign_id,c.asset_id,1::bigint AS event_count FROM public.ad_clicks c
 UNION ALL
 SELECT a.campaign_id,a.asset_id,a.event_count FROM sabinapp_metrics.ad_monthly_archive a WHERE a.event_kind='click';
REVOKE ALL ON sabinapp_metrics.ad_impression_counts,sabinapp_metrics.ad_click_counts FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.get_admin_ad_metrics(p_campaign_ids uuid[])
 RETURNS TABLE(campaign_id uuid, total_impressions bigint, total_clicks bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
 SELECT c.id,
 (SELECT coalesce(sum(event_count),0)::bigint FROM sabinapp_metrics.ad_impression_counts i WHERE i.campaign_id=c.id),
 (SELECT coalesce(sum(event_count),0)::bigint FROM sabinapp_metrics.ad_click_counts a WHERE a.campaign_id=c.id)
 FROM public.ad_campaigns c
 WHERE cardinality(p_campaign_ids) BETWEEN 1 AND 100
 AND c.id=ANY(p_campaign_ids)
 AND auth.uid() IS NOT NULL
 AND public.is_current_user_adult()
 AND public.is_profile_complete(auth.uid())
 AND public.has_permission('admin.manage_ads')
$function$;

CREATE OR REPLACE FUNCTION public.get_owner_ad_metrics()
 RETURNS TABLE(campaign_id uuid, total_impressions bigint, total_clicks bigint, assets jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

    select

        c.id as campaign_id,

        coalesce(
            campaign_impressions.total,
            0
        )::bigint as total_impressions,

        coalesce(
            campaign_clicks.total,
            0
        )::bigint as total_clicks,

        coalesce(
            asset_metrics.items,
            '[]'::jsonb
        ) as assets

    from public.ad_campaigns c

    inner join public.businesses b
        on b.id = c.advertiser_business_id


    -- =====================================================
    -- IMPRESIONES TOTALES DE LA CAMPAÑA
    -- =====================================================

    left join lateral (

        select

            coalesce(sum(event_count),0)::bigint as total

        FROM sabinapp_metrics.ad_impression_counts i

        where i.campaign_id = c.id

    ) as campaign_impressions
        on true


    -- =====================================================
    -- CLICS TOTALES DE LA CAMPAÑA
    -- =====================================================

    left join lateral (

        select

            coalesce(sum(event_count),0)::bigint as total

        FROM sabinapp_metrics.ad_click_counts cl

        where cl.campaign_id = c.id

    ) as campaign_clicks
        on true


    -- =====================================================
    -- DESGLOSE POR ARCHIVO PUBLICITARIO
    -- =====================================================

    left join lateral (

        select

            jsonb_agg(

                jsonb_build_object(

                    'assetId',
                    a.id,

                    'assetType',
                    a.asset_type::text,

                    'sortOrder',
                    a.sort_order,

                    'impressions',
                    coalesce(
                        asset_impressions.total,
                        0
                    ),

                    'clicks',
                    coalesce(
                        asset_clicks.total,
                        0
                    )

                )

                order by
                    a.sort_order,
                    a.id

            ) as items

        from public.ad_assets a


        -- Impresiones de este archivo.

        left join lateral (

            select

                coalesce(sum(event_count),0)::bigint as total

            FROM sabinapp_metrics.ad_impression_counts i

            where i.campaign_id = c.id

              and i.asset_id = a.id

        ) as asset_impressions
            on true


        -- Clics de este archivo.

        left join lateral (

            select

                coalesce(sum(event_count),0)::bigint as total

            FROM sabinapp_metrics.ad_click_counts cl

            where cl.campaign_id = c.id

              and cl.asset_id = a.id

        ) as asset_clicks
            on true


        where a.campaign_id = c.id

    ) as asset_metrics
        on true


    -- =====================================================
    -- REGLA PRINCIPAL DE SEGURIDAD
    --
    -- El usuario autenticado solo obtiene las
    -- estadísticas de campañas vinculadas a negocios
    -- donde él es el propietario.
    --
    -- No recibe un owner_id ni campaign_id desde el
    -- navegador para decidir qué datos puede consultar.
    -- =====================================================

    WHERE public.is_current_user_adult() AND b.owner_id = (
        select auth.uid()
    )

    order by c.created_at desc;

$function$;

CREATE OR REPLACE FUNCTION public.get_owner_ad_metrics_v2()
 RETURNS TABLE(campaign_id uuid, total_appearances bigint, total_impressions bigint, total_clicks bigint, assets jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

    select

        c.id as campaign_id,


        -- =============================================
        -- APARICIONES DEL ANUNCIO COMPLETO
        -- =============================================

        (

            select coalesce(sum(event_count),0)::bigint

            FROM sabinapp_metrics.ad_impression_counts i

            where i.campaign_id = c.id

              and i.impression_kind = 'appearance'

        ) as total_appearances,


        -- =============================================
        -- IMPRESIONES DE IMÁGENES Y VIDEOS
        -- =============================================

        (

            select coalesce(sum(event_count),0)::bigint

            FROM sabinapp_metrics.ad_impression_counts i

            where i.campaign_id = c.id

              and i.impression_kind = 'asset'

        ) as total_impressions,


        -- =============================================
        -- CLICS TOTALES
        -- =============================================

        (

            select coalesce(sum(event_count),0)::bigint

            FROM sabinapp_metrics.ad_click_counts cl

            where cl.campaign_id = c.id

        ) as total_clicks,


        -- =============================================
        -- RENDIMIENTO POR ARCHIVO
        -- =============================================

        coalesce(

            (

                select jsonb_agg(

                    jsonb_build_object(

                        'assetId',
                        a.id,

                        'assetType',
                        a.asset_type::text,

                        'sortOrder',
                        a.sort_order,

                        'impressions',

                        (

                            select coalesce(sum(event_count),0)::bigint

                            FROM sabinapp_metrics.ad_impression_counts i

                            where i.campaign_id = c.id

                              and i.asset_id = a.id

                              and i.impression_kind = 'asset'

                        ),

                        'clicks',

                        (

                            select coalesce(sum(event_count),0)::bigint

                            FROM sabinapp_metrics.ad_click_counts cl

                            where cl.campaign_id = c.id

                              and cl.asset_id = a.id

                        )

                    )

                    order by
                        a.sort_order,
                        a.id

                )

                from public.ad_assets a

                where a.campaign_id = c.id

            ),

            '[]'::jsonb

        ) as assets


    from public.ad_campaigns c


    -- ================================================
    -- SEGURIDAD: SOLO NEGOCIOS DEL PROPIETARIO
    -- ================================================

    inner join public.businesses b

        on b.id = c.advertiser_business_id


    WHERE public.is_current_user_adult() AND b.owner_id = (

        select auth.uid()

    )


    order by c.created_at desc;

$function$;

CREATE OR REPLACE FUNCTION public.resubmit_interstitial_ad_request_storage(p_campaign_id uuid, p_title text, p_description text, p_requested_days integer, p_start_mode text, p_requested_start_at timestamp with time zone, p_target_kind text, p_target_contact_method_id uuid, p_asset_mode text, p_storage_paths text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;
  business_row record;
  contact_row record;
  settings_row record;

  clean_title text;
  clean_description text;
  clean_asset_mode text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  final_requested_start_at timestamptz;

  resolved_target_url text;
  resolved_target_label text;

  asset_count integer;
  asset_index integer;

  duplicate_path_count integer;
begin


    -- L4.6.4C: adult access guard

    IF public.is_current_user_adult()
       IS DISTINCT FROM true
    THEN

        RAISE EXCEPTION
            'Debes ser mayor de edad para realizar esta operacion comercial.'

        USING ERRCODE = '42501';

    END IF;



  -- =======================================================
  -- 1. AUTENTICACION
  -- =======================================================

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para corregir un anuncio.';
  end if;


  -- =======================================================
  -- 2. PERFIL ACTIVO Y COMPLETO
  -- =======================================================

  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo.';
  end if;


  -- =======================================================
  -- 3. BLOQUEAR Y VALIDAR CAMPANA
  -- =======================================================

  select
    c.id,
    c.advertiser_business_id,
    c.campaign_type,
    c.status,
    c.requested_days,
    c.correction_requested_at
  into campaign_row
  from public.ad_campaigns c
  where c.id = p_campaign_id
  for update;


  if not found then
    raise exception
      'No se encontró el anuncio.';
  end if;


  if campaign_row.campaign_type <>
     'interstitial'::public.ad_campaign_type then
    raise exception
      'Este anuncio no pertenece a Campaña B.';
  end if;


  if campaign_row.requested_days is null then
    raise exception
      'Este anuncio pertenece al modelo anterior.';
  end if;


  if campaign_row.status <>
       'draft'::public.ad_campaign_status
     or campaign_row.correction_requested_at is null then
    raise exception
      'Este anuncio no está disponible para correcciones.';
  end if;


  -- =======================================================
  -- 4. NO DEBE TENER PAGO
  -- =======================================================

  if exists (
    select 1
    from public.ad_payments p
    where p.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se puede modificar un anuncio que ya tiene un pago asociado.';
  end if;


  -- =======================================================
  -- 5. NO DEBE TENER METRICAS
  --
  -- Vamos a reemplazar filas ad_assets.
  -- Si ya existieran métricas, debemos preservar sus IDs.
  -- =======================================================

  if exists (
    select 1
    from sabinapp_metrics.ad_impression_counts i
    where i.campaign_id = p_campaign_id
  )
  or exists (
    select 1
    from sabinapp_metrics.ad_click_counts c
    where c.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se pueden reemplazar los archivos de un anuncio que ya tiene métricas.';
  end if;


  -- =======================================================
  -- 6. NEGOCIO Y OWNERSHIP
  -- =======================================================

  select
    b.id,
    b.name,
    b.slug,
    b.owner_id,
    b.status,
    b.is_published,
    b.expires_at
  into business_row
  from public.businesses b
  where b.id = campaign_row.advertiser_business_id
    and b.owner_id = current_user_id
    and b.status = 'published'
    and b.is_published = true
    and (
      b.expires_at is null
      or b.expires_at >= now()
    )
  limit 1;


  if not found then
    raise exception
      'El negocio ya no está disponible para publicidad.';
  end if;


  -- =======================================================
  -- 7. CONFIGURACION GLOBAL
  -- =======================================================

  select
    s.max_assets_interstitial,
    s.max_image_size_kb,
    s.max_video_size_kb
  into settings_row
  from public.ad_settings s
  where s.id = true
  limit 1;


  if not found then
    raise exception
      'No se encontró la configuración publicitaria.';
  end if;


  -- =======================================================
  -- 8. TITULO Y DESCRIPCION
  -- =======================================================

  clean_title :=
    trim(coalesce(p_title, ''));


  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(
      trim(coalesce(p_description, '')),
      ''
    );


  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  -- =======================================================
  -- 9. DURACION
  -- =======================================================

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  -- =======================================================
  -- 10. INICIO
  -- =======================================================

  if p_start_mode not in (
    'asap',
    'scheduled'
  ) then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora de inicio.';
    end if;


    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;


    final_requested_start_at :=
      p_requested_start_at;

  end if;


  -- =======================================================
  -- 11. MODO DE ASSETS
  -- =======================================================

  clean_asset_mode :=
    lower(
      trim(
        coalesce(
          p_asset_mode,
          ''
        )
      )
    );


  if clean_asset_mode not in (
    'images',
    'video'
  ) then
    raise exception
      'El formato del anuncio emergente no es válido.';
  end if;


  asset_count :=
    coalesce(
      array_length(
        p_storage_paths,
        1
      ),
      0
    );


  -- =======================================================
  -- 12. CANTIDAD
  -- =======================================================

  if clean_asset_mode = 'images' then

    if asset_count < 1
       or asset_count >
          settings_row.max_assets_interstitial then

      raise exception
        'La campaña emergente debe contener entre 1 y % imágenes.',
        settings_row.max_assets_interstitial;

    end if;


  elsif clean_asset_mode = 'video' then

    if asset_count <> 1 then
      raise exception
        'La campaña emergente con video debe contener exactamente un archivo.';
    end if;

  end if;


  -- =======================================================
  -- 13. EVITAR RUTAS DUPLICADAS
  -- =======================================================

  select
    count(*) -
    count(
      distinct trim(
        both '/'
        from trim(
          coalesce(
            u.path_value,
            ''
          )
        )
      )
    )
  into duplicate_path_count
  from unnest(p_storage_paths)
    as u(path_value);


  if duplicate_path_count > 0 then
    raise exception
      'No puedes utilizar el mismo archivo más de una vez.';
  end if;


  -- =======================================================
  -- 14. VALIDAR CADA OBJETO STORAGE
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          coalesce(
            p_storage_paths[asset_index],
            ''
          )
        )
      );


    if clean_storage_path = '' then
      raise exception
        'Una de las rutas Storage está vacía.';
    end if;


    if split_part(
      clean_storage_path,
      '/',
      1
    ) <> business_row.id::text then

      raise exception
        'Uno de los archivos no pertenece al negocio anunciante.';

    end if;


    select
      o.metadata
    into storage_metadata
    from storage.objects o
    where o.bucket_id = 'ad-assets'
      and o.name = clean_storage_path
    limit 1;


    if not found then
      raise exception
        'No se encontró uno de los archivos del anuncio en Storage.';
    end if;


    storage_mime_type :=
      lower(
        coalesce(
          storage_metadata ->> 'mimetype',
          ''
        )
      );


    storage_size_bytes :=
      coalesce(
        nullif(
          storage_metadata ->> 'size',
          ''
        )::bigint,
        0
      );


    if storage_size_bytes <= 0 then
      raise exception
        'Uno de los archivos está vacío o no tiene tamaño válido.';
    end if;


    -- =====================================================
    -- IMAGENES
    -- =====================================================

    if clean_asset_mode = 'images' then

      if storage_mime_type not in (
        'image/jpeg',
        'image/png',
        'image/webp'
      ) then
        raise exception
          'Campaña B en modo imágenes sólo acepta JPEG, PNG o WebP.';
      end if;


      if storage_size_bytes >
         (
           settings_row.max_image_size_kb
           * 1024
         ) then

        raise exception
          'Cada imagen del anuncio puede pesar como máximo % KB.',
          settings_row.max_image_size_kb;

      end if;


    -- =====================================================
    -- VIDEO
    -- =====================================================

    elsif clean_asset_mode = 'video' then

      if storage_mime_type not in (
        'video/mp4',
        'video/webm'
      ) then
        raise exception
          'Campaña B en modo video sólo acepta MP4 o WebM.';
      end if;


      if storage_size_bytes >
         (
           settings_row.max_video_size_kb
           * 1024
         ) then

        raise exception
          'El video del anuncio puede pesar como máximo % KB.',
          settings_row.max_video_size_kb;

      end if;

    end if;

  end loop;


  -- =======================================================
  -- 15. DESTINO
  -- =======================================================

  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere seleccionar un contacto.';
    end if;


    resolved_target_url :=
      '/negocio/' || business_row.slug;


    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto del negocio.';
    end if;


    select
      cm.id,
      cm.type,
      cm.label
    into contact_row
    from public.contact_methods cm
    where cm.id = p_target_contact_method_id
      and cm.business_id = business_row.id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;


    if not found then
      raise exception
        'El contacto seleccionado ya no está disponible.';
    end if;


    resolved_target_url :=
      public.get_ad_contact_target_url(
        business_row.id,
        p_target_contact_method_id
      );


    resolved_target_label :=
      left(
        coalesce(
          nullif(
            trim(contact_row.label),
            ''
          ),
          case lower(contact_row.type::text)
            when 'whatsapp' then 'WhatsApp'
            when 'phone' then 'Llamar'
            when 'email' then 'Enviar correo'
            when 'facebook' then 'Facebook'
            when 'instagram' then 'Instagram'
            when 'tiktok' then 'TikTok'
            when 'x' then 'X'
            when 'messenger' then 'Messenger'
            when 'website' then 'Sitio web'
            else 'Contactar'
          end
        ),
        80
      );


  else

    raise exception
      'El destino seleccionado no es válido.';

  end if;


  -- =======================================================
  -- 16. ACTUALIZAR CAMPANA
  -- =======================================================

  update public.ad_campaigns
  set
    title =
      clean_title,

    description =
      clean_description,

    price_mxn =
      p_requested_days * 100,

    requested_days =
      p_requested_days,

    daily_price_mxn =
      100,

    start_mode =
      p_start_mode,

    requested_start_at =
      final_requested_start_at,

    starts_at =
      null,

    ends_at =
      null,

    target_kind =
      p_target_kind,

    target_contact_method_id =
      case
        when p_target_kind = 'contact'
          then p_target_contact_method_id
        else null
      end,

    target_label =
      resolved_target_label,

    target_url =
      resolved_target_url,

    placement_scope = array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    priority =
      0,

    probability_weight =
      1,

    status =
      'pending_review'::public.ad_campaign_status,

    submitted_at =
      now(),

    reviewed_by =
      null,

    reviewed_at =
      null,

    rejection_reason =
      null,

    correction_requested_at =
      null,

    correction_notes =
      null,

    updated_at =
      now()

  where id = p_campaign_id;


  -- =======================================================
  -- 17. REEMPLAZAR FILAS DE ASSETS
  --
  -- Es seguro porque arriba comprobamos:
  -- - sin pago;
  -- - sin impresiones;
  -- - sin clics.
  --
  -- La eliminación física del objeto Storage anterior
  -- se realizará posteriormente desde Server Action.
  -- =======================================================

  delete from public.ad_assets
  where campaign_id = p_campaign_id;


  -- =======================================================
  -- 18. CREAR NUEVA COMPOSICION
  -- =======================================================

  for asset_index in 1..asset_count loop

    clean_storage_path :=
      trim(
        both '/'
        from trim(
          p_storage_paths[asset_index]
        )
      );


    insert into public.ad_assets (
      campaign_id,
      asset_type,
      url,
      storage_bucket,
      storage_path,
      alt_text,
      sort_order,
      duration_seconds,
      is_active
    )
    values (
      p_campaign_id,

      case
        when clean_asset_mode = 'images'
          then 'image'::public.ad_asset_type
        else 'video'::public.ad_asset_type
      end,

      null,

      'ad-assets',

      clean_storage_path,

      left(
        clean_title ||
        ' - anuncio de ' ||
        business_row.name,
        160
      ),

      asset_index - 1,

      null,

      true
    );

  end loop;


  return p_campaign_id;

end;
$function$;
DO $verify$
BEGIN
 IF EXISTS (SELECT 1 FROM sabinapp_metrics.ad_monthly_archive) THEN RAISE EXCEPTION 'Archive must start empty'; END IF;
 IF (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.ad_impression_counts)<>(SELECT count(*) FROM public.ad_impressions)
 OR (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.ad_click_counts)<>(SELECT count(*) FROM public.ad_clicks) THEN RAISE EXCEPTION 'Metric reconciliation failed'; END IF;
 IF has_schema_privilege('anon','sabinapp_metrics','USAGE') OR has_schema_privilege('authenticated','sabinapp_metrics','USAGE') OR has_schema_privilege('service_role','sabinapp_metrics','USAGE') THEN RAISE EXCEPTION 'Internal schema exposed'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
