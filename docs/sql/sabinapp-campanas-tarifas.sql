-- Aplicar en el SQL Editor de la beta antes de desplegar la aplicación.
begin;

-- Detenerse si las funciones instaladas tienen cambios locales de permisos o negocio.
-- Se normalizan solamente los saltos de línea y el espacio exterior.
do $preflight$
declare
  expected record;
  actual text;
begin
  for expected in select * from (values
    ('public.submit_ad_request_storage(uuid,text,text,integer,text,timestamptz,text,uuid,text,text)', 'e95861404ae46c12ec42321a6ebcef2a'),
    ('public.resubmit_ad_request_storage(uuid,text,text,integer,text,timestamptz,text,uuid,text,text)', 'e60803d62308645783f22ef146f4f87a'),
    ('public.approve_ad_request(uuid)', 'f3f5bb2320eb44129cacdce39e3e9ace'),
    ('public.verify_ad_payment(uuid,text)', '729380c3ef4c5768dd288eab327727c8')
  ) as baseline(signature, digest) loop
    select md5(btrim(replace(prosrc, chr(13), ''), E' \t\n'))
      into actual from pg_proc where oid = to_regprocedure(expected.signature);
    if actual is distinct from expected.digest then
      raise exception 'Revisar la definición instalada de % antes de migrar.', expected.signature;
    end if;
  end loop;
end;
$preflight$;

alter table public.ad_campaigns
  add column billing_unit text not null default 'day',
  add constraint ad_campaigns_billing_unit_valid check (
    billing_unit = 'day' or (
      billing_unit = 'week' and campaign_type = 'fixed_banner'
      and requested_days is not null and requested_days > 0 and requested_days % 7 = 0
      and price_mxn is not null and price_mxn = requested_days / 7 * 150::numeric
    )
  );

create or replace function public.submit_fixed_banner_priced(
  p_business_id uuid,
  p_title text,
  p_description text,
  p_requested_days integer,
  p_billing_unit text,
  p_start_mode text,
  p_requested_start_at timestamp with time zone,
  p_target_kind text,
  p_target_contact_method_id uuid,
  p_storage_bucket text,
  p_storage_path text
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  current_user_id uuid;

  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  resolved_target_url text;
  resolved_target_label text;

  new_campaign_id uuid;

  final_requested_start_at timestamptz;
begin

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para solicitar un anuncio.';
  end if;


  if not exists (
    select 1
    from public.profiles p
    where p.id = current_user_id
      and p.status = 'active'
      and p.profile_completed_at is not null
  ) then
    raise exception
      'Debes tener un perfil activo y completo para solicitar anuncios.';
  end if;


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
  where b.id = p_business_id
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
      'Sólo puedes solicitar anuncios para uno de tus negocios publicados.';
  end if;


  clean_title := trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  if p_billing_unit is null or p_billing_unit not in ('day', 'week')
     or (p_billing_unit = 'week' and p_requested_days % 7 <> 0) then
    raise exception 'Selecciona días completos o semanas de siete días.';
  end if;

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;

  if p_start_mode = 'asap' then
    final_requested_start_at := null;
  else
    if p_requested_start_at is null then
      raise exception
        'Debes seleccionar fecha y hora para un anuncio programado.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La fecha y hora solicitadas deben estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;
  end if;


  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );

  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;

  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;

  if split_part(clean_storage_path, '/', 1)
     <> p_business_id::text then
    raise exception
      'La ruta Storage no pertenece al negocio seleccionado.';
  end if;


  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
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


  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;

  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;

  if storage_size_bytes > (5 * 1024 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 5 MB.';
  end if;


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
      and cm.business_id = p_business_id
      and cm.is_active = true
      and cm.is_approved = true
    limit 1;

    if not found then
      raise exception
        'El contacto seleccionado no está disponible para este negocio.';
    end if;

    resolved_target_url :=
      public.get_ad_contact_target_url(
        p_business_id,
        p_target_contact_method_id
      );

    resolved_target_label :=
      left(
        coalesce(
          nullif(trim(contact_row.label), ''),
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


  insert into public.ad_campaigns (
    advertiser_business_id,
    title,
    description,
    campaign_type,
    status,
    price_mxn,
    billing_unit,
    requested_days,
    daily_price_mxn,
    start_mode,
    requested_start_at,
    starts_at,
    ends_at,
    target_kind,
    target_contact_method_id,
    target_label,
    target_url,
    placement_scope,
    priority,
    probability_weight,
    created_by,
    submitted_at,
    reviewed_by,
    reviewed_at,
    rejection_reason,
    correction_requested_at,
    correction_notes
  )
  values (
    p_business_id,
    clean_title,
    clean_description,
    'fixed_banner'::public.ad_campaign_type,
    'pending_review'::public.ad_campaign_status,
    case when p_billing_unit = 'week' then p_requested_days / 7 * 150::numeric else p_requested_days * 50::numeric end,
    p_billing_unit,
    p_requested_days,
    50,
    p_start_mode,
    final_requested_start_at,
    null,
    null,
    p_target_kind,
    case
      when p_target_kind = 'contact'
        then p_target_contact_method_id
      else null
    end,
    resolved_target_label,
    resolved_target_url,
    array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],
    0,
    1,
    current_user_id,
    now(),
    null,
    null,
    null,
    null,
    null
  )
  returning id
  into new_campaign_id;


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
    new_campaign_id,
    'image'::public.ad_asset_type,
    null,
    clean_storage_bucket,
    clean_storage_path,
    left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),
    0,
    null,
    true
  );


  return new_campaign_id;

end;
$function$;
revoke all on function public.submit_fixed_banner_priced(uuid,text,text,integer,text,text,timestamptz,text,uuid,text,text) from public, anon;
grant execute on function public.submit_fixed_banner_priced(uuid,text,text,integer,text,text,timestamptz,text,uuid,text,text) to authenticated;


create or replace function public.resubmit_fixed_banner_priced(
  p_campaign_id uuid,
  p_title text,
  p_description text,
  p_requested_days integer,
  p_billing_unit text,
  p_start_mode text,
  p_requested_start_at timestamp with time zone,
  p_target_kind text,
  p_target_contact_method_id uuid,
  p_storage_bucket text,
  p_storage_path text
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  current_user_id uuid;

  campaign_row record;
  business_row record;
  contact_row record;

  clean_title text;
  clean_description text;

  clean_storage_bucket text;
  clean_storage_path text;

  storage_metadata jsonb;
  storage_mime_type text;
  storage_size_bytes bigint;

  final_requested_start_at timestamptz;

  resolved_target_url text;
  resolved_target_label text;

  existing_asset_id uuid;
  asset_count bigint;
begin

  current_user_id := auth.uid();

  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para corregir un anuncio.';
  end if;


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
     'fixed_banner'::public.ad_campaign_type then
    raise exception
      'Este tipo de campaña no puede editarse desde este formulario.';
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


  if exists (
    select 1
    from public.ad_payments p
    where p.campaign_id = p_campaign_id
  ) then
    raise exception
      'No se puede modificar un anuncio que ya tiene un pago asociado.';
  end if;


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


  clean_title :=
    trim(coalesce(p_title, ''));

  if char_length(clean_title) < 3
     or char_length(clean_title) > 120 then
    raise exception
      'El título debe tener entre 3 y 120 caracteres.';
  end if;


  clean_description :=
    nullif(trim(coalesce(p_description, '')), '');

  if clean_description is not null
     and char_length(clean_description) > 500 then
    raise exception
      'La descripción no puede superar 500 caracteres.';
  end if;


  if p_billing_unit is null or p_billing_unit not in ('day', 'week')
     or (p_billing_unit = 'week' and p_requested_days % 7 <> 0) then
    raise exception 'Selecciona días completos o semanas de siete días.';
  end if;

  if p_requested_days is null
     or p_requested_days < 1 then
    raise exception
      'Debes contratar al menos un día de publicidad.';
  end if;


  if p_start_mode not in ('asap', 'scheduled') then
    raise exception
      'La opción de inicio seleccionada no es válida.';
  end if;


  if p_start_mode = 'asap' then

    final_requested_start_at := null;

  else

    if p_requested_start_at is null then
      raise exception
        'Debes indicar fecha y hora de inicio.';
    end if;

    if p_requested_start_at <= now() then
      raise exception
        'La nueva fecha solicitada debe estar en el futuro.';
    end if;

    final_requested_start_at :=
      p_requested_start_at;

  end if;


  clean_storage_bucket :=
    trim(coalesce(p_storage_bucket, ''));

  clean_storage_path :=
    trim(
      both '/'
      from trim(coalesce(p_storage_path, ''))
    );


  if clean_storage_bucket <> 'ad-assets' then
    raise exception
      'El archivo del anuncio debe almacenarse en ad-assets.';
  end if;


  if clean_storage_path = '' then
    raise exception
      'No se recibió la ruta del archivo del anuncio.';
  end if;


  if split_part(clean_storage_path, '/', 1)
     <> business_row.id::text then
    raise exception
      'La ruta Storage no pertenece al negocio anunciante.';
  end if;


  select o.metadata
  into storage_metadata
  from storage.objects o
  where o.bucket_id = clean_storage_bucket
    and o.name = clean_storage_path
  limit 1;

  if not found then
    raise exception
      'No se encontró el archivo del anuncio en Storage.';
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


  if storage_mime_type not in (
    'image/jpeg',
    'image/png',
    'image/webp'
  ) then
    raise exception
      'Campaña A sólo acepta imágenes JPEG, PNG o WebP.';
  end if;


  if storage_size_bytes <= 0 then
    raise exception
      'El archivo del anuncio está vacío o no tiene tamaño válido.';
  end if;


  if storage_size_bytes > (5 * 1024 * 1024) then
    raise exception
      'La imagen del anuncio no puede superar 5 MB.';
  end if;


  if p_target_kind = 'business_page' then

    if p_target_contact_method_id is not null then
      raise exception
        'La página del negocio no requiere contacto.';
    end if;

    resolved_target_url :=
      '/negocio/' || business_row.slug;

    resolved_target_label :=
      'Ver negocio';


  elsif p_target_kind = 'contact' then

    if p_target_contact_method_id is null then
      raise exception
        'Debes seleccionar un contacto.';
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
          nullif(trim(contact_row.label), ''),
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


  select count(*)
  into asset_count
  from public.ad_assets a
  where a.campaign_id = p_campaign_id;


  if asset_count <> 1 then
    raise exception
      'El anuncio debe contener exactamente una imagen.';
  end if;


  select a.id
  into existing_asset_id
  from public.ad_assets a
  where a.campaign_id = p_campaign_id
  limit 1;


  if existing_asset_id is null then
    raise exception
      'No se encontró la imagen del anuncio.';
  end if;


  update public.ad_campaigns
  set
    title = clean_title,
    description = clean_description,

    price_mxn = case when p_billing_unit = 'week' then p_requested_days / 7 * 150::numeric else p_requested_days * 50::numeric end,
    billing_unit = p_billing_unit,
    requested_days = p_requested_days,
    daily_price_mxn = 50,

    start_mode = p_start_mode,
    requested_start_at =
      final_requested_start_at,

    starts_at = null,
    ends_at = null,

    target_kind = p_target_kind,

    target_contact_method_id =
      case
        when p_target_kind = 'contact'
          then p_target_contact_method_id
        else null
      end,

    target_label = resolved_target_label,
    target_url = resolved_target_url,

    placement_scope = array[
      'home',
      'negocios',
      'productos',
      'noticias',
      'clima',
      'business_profile'
    ]::text[],

    priority = 0,
    probability_weight = 1,

    status =
      'pending_review'::public.ad_campaign_status,

    submitted_at = now(),

    reviewed_by = null,
    reviewed_at = null,

    rejection_reason = null,

    correction_requested_at = null,
    correction_notes = null,

    updated_at = now()

  where id = p_campaign_id;


  update public.ad_assets
  set
    asset_type =
      'image'::public.ad_asset_type,

    url = null,

    storage_bucket =
      clean_storage_bucket,

    storage_path =
      clean_storage_path,

    alt_text = left(
      clean_title ||
      ' - anuncio de ' ||
      business_row.name,
      160
    ),

    sort_order = 0,

    duration_seconds = null,

    is_active = true,

    updated_at = now()

  where id = existing_asset_id;


  return p_campaign_id;

end;
$function$;
revoke all on function public.resubmit_fixed_banner_priced(uuid,text,text,integer,text,text,timestamptz,text,uuid,text,text) from public, anon;
grant execute on function public.resubmit_fixed_banner_priced(uuid,text,text,integer,text,text,timestamptz,text,uuid,text,text) to authenticated;


CREATE OR REPLACE FUNCTION public.approve_ad_request(p_campaign_id uuid)
 RETURNS TABLE(payment_id uuid, payment_reference text, expected_amount_mxn numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;

  created_payment
    public.ad_payments%rowtype;

  active_asset_count integer;
  active_image_count integer;
  active_video_count integer;

  invalid_storage_count integer;
  missing_storage_count integer;
  invalid_media_count integer;

begin

  current_user_id :=
    auth.uid();


  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para revisar anuncios.';
  end if;


  if not public.has_permission(
    'admin.manage_ads'
  ) then
    raise exception
      'No tienes permiso para administrar anuncios.';
  end if;


  -- -------------------------------------------------------
  -- Bloquear campaña.
  -- -------------------------------------------------------

  select
    c.id,
    c.advertiser_business_id,
    c.status,
    c.campaign_type,

    c.price_mxn,
    c.requested_days,
    c.billing_unit,
    c.daily_price_mxn,

    c.start_mode,
    c.requested_start_at,

    b.status
      as business_status,

    b.is_published
      as business_is_published,

    b.expires_at
      as business_expires_at

  into campaign_row

  from public.ad_campaigns c

  join public.businesses b
    on b.id =
      c.advertiser_business_id

  where c.id =
    p_campaign_id

  for update of c;


  if not found then
    raise exception
      'No se encontró el anuncio solicitado.';
  end if;


  if campaign_row.requested_days
     is null then

    raise exception
      'Esta campaña pertenece al modelo anterior y no usa este flujo de revisión.';

  end if;


  if campaign_row.status <>
     'pending_review'::public.ad_campaign_status then

    raise exception
      'Sólo pueden aprobarse anuncios pendientes de revisión.';

  end if;


  -- -------------------------------------------------------
  -- El negocio sigue publicado.
  -- -------------------------------------------------------

  if campaign_row.business_status <>
       'published'
     or campaign_row.business_is_published
       is not true then

    raise exception
      'El negocio ya no está publicado y el anuncio no puede aprobarse.';

  end if;


  if campaign_row.business_expires_at
       is not null
     and campaign_row.business_expires_at
       < now() then

    raise exception
      'El negocio está vencido y el anuncio no puede aprobarse.';

  end if;


  -- -------------------------------------------------------
  -- Precio general.
  -- -------------------------------------------------------

  if campaign_row.price_mxn <>
     (
       case when campaign_row.billing_unit = 'week'
         then campaign_row.requested_days / 7 * 150::numeric
         else campaign_row.requested_days * campaign_row.daily_price_mxn end
     ) then

    raise exception
      'El precio del anuncio no coincide con su duración.';

  end if;


  -- -------------------------------------------------------
  -- Contar assets activos.
  -- -------------------------------------------------------

  select
    count(*) filter (
      where a.is_active = true
    ),

    count(*) filter (
      where
        a.is_active = true
        and a.asset_type =
          'image'::public.ad_asset_type
    ),

    count(*) filter (
      where
        a.is_active = true
        and a.asset_type =
          'video'::public.ad_asset_type
    )

  into
    active_asset_count,
    active_image_count,
    active_video_count

  from public.ad_assets a

  where a.campaign_id =
    p_campaign_id;


  -- =======================================================
  -- CAMPAÑA A
  -- =======================================================

  if campaign_row.campaign_type =
     'fixed_banner'::public.ad_campaign_type then


    if campaign_row.daily_price_mxn <> 50 then
      raise exception
        'El precio diario del anuncio fijo no es válido.';
    end if;


    if active_asset_count <> 1
       or active_image_count <> 1
       or active_video_count <> 0 then

      raise exception
        'El anuncio fijo debe tener exactamente una imagen activa.';

    end if;


  -- =======================================================
  -- CAMPAÑA B
  -- =======================================================

  elsif campaign_row.campaign_type =
        'interstitial'::public.ad_campaign_type then


    if campaign_row.daily_price_mxn <> 100 then
      raise exception
        'El precio diario de la campaña emergente no es válido.';
    end if;


    if not (
      (
        active_image_count
          between 1 and 6

        and active_video_count = 0

        and active_asset_count =
          active_image_count
      )
      or
      (
        active_video_count = 1

        and active_image_count = 0

        and active_asset_count = 1
      )
    ) then

      raise exception
        'La campaña emergente debe contener de 1 a 6 imágenes o exactamente un video.';

    end if;


    -- -----------------------------------------------------
    -- Campaña B debe utilizar Supabase Storage.
    -- -----------------------------------------------------

    select
      count(*)

    into invalid_storage_count

    from public.ad_assets a

    where a.campaign_id =
      p_campaign_id

      and a.is_active = true

      and (
        a.storage_bucket
          is distinct from 'ad-assets'

        or a.storage_path
          is null
      );


    if invalid_storage_count <> 0 then
      raise exception
        'La campaña emergente contiene archivos fuera de Supabase Storage.';
    end if;


    -- -----------------------------------------------------
    -- Todos los objetos deben seguir existiendo.
    -- -----------------------------------------------------

    select
      count(*)

    into missing_storage_count

    from public.ad_assets a

    left join storage.objects o
      on o.bucket_id =
        a.storage_bucket

      and o.name =
        a.storage_path

    where a.campaign_id =
      p_campaign_id

      and a.is_active = true

      and o.id is null;


    if missing_storage_count <> 0 then
      raise exception
        'Uno o más archivos de la campaña emergente ya no existen en Storage.';
    end if;


    -- -----------------------------------------------------
    -- MIME y tamaño siguen siendo válidos.
    -- -----------------------------------------------------

    select
      count(*)

    into invalid_media_count

    from public.ad_assets a

    join storage.objects o
      on o.bucket_id =
        a.storage_bucket

      and o.name =
        a.storage_path

    where a.campaign_id =
      p_campaign_id

      and a.is_active = true

      and (
        (
          a.asset_type =
            'image'::public.ad_asset_type

          and (
            o.metadata ->> 'mimetype'
              not in (
                'image/jpeg',
                'image/png',
                'image/webp'
              )

            or coalesce(
              (o.metadata ->> 'size')::bigint,
              0
            ) <= 0

            or coalesce(
              (o.metadata ->> 'size')::bigint,
              0
            ) > 1000 * 1024
          )
        )

        or

        (
          a.asset_type =
            'video'::public.ad_asset_type

          and (
            o.metadata ->> 'mimetype'
              not in (
                'video/mp4',
                'video/webm'
              )

            or coalesce(
              (o.metadata ->> 'size')::bigint,
              0
            ) <= 0

            or coalesce(
              (o.metadata ->> 'size')::bigint,
              0
            ) > 16000 * 1024
          )
        )
      );


    if invalid_media_count <> 0 then
      raise exception
        'Uno o más archivos de la campaña emergente no cumplen las reglas de formato o tamaño.';
    end if;


  else

    raise exception
      'Este tipo de anuncio no puede aprobarse con este flujo.';

  end if;


  -- -------------------------------------------------------
  -- No debe existir pago previo.
  -- -------------------------------------------------------

  if exists (
    select 1

    from public.ad_payments p

    where p.campaign_id =
      p_campaign_id
  ) then

    raise exception
      'Este anuncio ya tiene un registro de pago.';

  end if;


  -- -------------------------------------------------------
  -- Aprobar contenido.
  -- -------------------------------------------------------

  update public.ad_campaigns

  set
    status =
      'approved'::public.ad_campaign_status,

    reviewed_by =
      current_user_id,

    reviewed_at =
      now(),

    rejection_reason =
      null,

    correction_requested_at =
      null,

    correction_notes =
      null,

    updated_at =
      now()

  where id =
    p_campaign_id;


  -- -------------------------------------------------------
  -- Crear obligación de pago.
  -- -------------------------------------------------------

  insert into public.ad_payments (
    campaign_id,
    expected_amount_mxn,
    status
  )
  values (
    p_campaign_id,
    campaign_row.price_mxn,
    'pending'
  )
  returning *
  into created_payment;


  return query

  select
    created_payment.id,
    created_payment.payment_reference,
    created_payment.expected_amount_mxn;

end;
$function$;

CREATE OR REPLACE FUNCTION public.verify_ad_payment(p_campaign_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS TABLE(payment_reference text, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  current_user_id uuid;

  campaign_row record;

  payment_row
    public.ad_payments%rowtype;

  clean_notes text;

  effective_start timestamptz;
  effective_end timestamptz;

  active_asset_count integer;
  active_image_count integer;
  active_video_count integer;

  missing_storage_count integer;

begin

  current_user_id :=
    auth.uid();


  if current_user_id is null then
    raise exception
      'Debes iniciar sesión para verificar pagos.';
  end if;


  if not public.has_permission(
    'admin.manage_ads'
  ) then
    raise exception
      'No tienes permiso para verificar pagos de anuncios.';
  end if;


  clean_notes :=
    nullif(
      trim(
        coalesce(
          p_admin_notes,
          ''
        )
      ),
      ''
    );


  if clean_notes is not null
     and char_length(clean_notes) > 2000 then

    raise exception
      'Las observaciones no pueden superar 2000 caracteres.';

  end if;


  -- -------------------------------------------------------
  -- Bloquear campaña.
  -- -------------------------------------------------------

  select
    c.id,
    c.status,
    c.campaign_type,

    c.requested_days,
    c.billing_unit,
    c.daily_price_mxn,
    c.price_mxn,

    c.start_mode,
    c.requested_start_at,

    b.status
      as business_status,

    b.is_published
      as business_is_published,

    b.expires_at
      as business_expires_at

  into campaign_row

  from public.ad_campaigns c

  join public.businesses b
    on b.id =
      c.advertiser_business_id

  where c.id =
    p_campaign_id

  for update of c;


  if not found then
    raise exception
      'No se encontró el anuncio.';
  end if;


  if campaign_row.requested_days
     is null then

    raise exception
      'Este anuncio pertenece al modelo anterior.';

  end if;


  if campaign_row.status <>
     'approved'::public.ad_campaign_status then

    raise exception
      'Sólo pueden activarse anuncios aprobados.';

  end if;


  -- -------------------------------------------------------
  -- Negocio sigue publicado.
  -- -------------------------------------------------------

  if campaign_row.business_status <>
       'published'
     or campaign_row.business_is_published
       is not true then

    raise exception
      'El negocio ya no está publicado.';

  end if;


  if campaign_row.business_expires_at
       is not null
     and campaign_row.business_expires_at
       < now() then

    raise exception
      'El negocio está vencido.';

  end if;


  -- -------------------------------------------------------
  -- Precio por tipo de campaña.
  -- -------------------------------------------------------

  if campaign_row.campaign_type =
     'fixed_banner'::public.ad_campaign_type then

    if campaign_row.daily_price_mxn <> 50 then
      raise exception
        'El precio diario del anuncio fijo no es válido.';
    end if;

  elsif campaign_row.campaign_type =
        'interstitial'::public.ad_campaign_type then

    if campaign_row.daily_price_mxn <> 100 then
      raise exception
        'El precio diario de la campaña emergente no es válido.';
    end if;

  else

    raise exception
      'El tipo de campaña no puede activarse con este flujo.';

  end if;


  if campaign_row.price_mxn <>
     (
       case when campaign_row.billing_unit = 'week'
         then campaign_row.requested_days / 7 * 150::numeric
         else campaign_row.requested_days * campaign_row.daily_price_mxn end
     ) then

    raise exception
      'El precio del anuncio no coincide con su duración.';

  end if;


  -- -------------------------------------------------------
  -- Antes de activar Campaña B, revalidar composición.
  -- -------------------------------------------------------

  if campaign_row.campaign_type =
     'interstitial'::public.ad_campaign_type then


    select
      count(*) filter (
        where a.is_active = true
      ),

      count(*) filter (
        where
          a.is_active = true
          and a.asset_type =
            'image'::public.ad_asset_type
      ),

      count(*) filter (
        where
          a.is_active = true
          and a.asset_type =
            'video'::public.ad_asset_type
      )

    into
      active_asset_count,
      active_image_count,
      active_video_count

    from public.ad_assets a

    where a.campaign_id =
      p_campaign_id;


    if not (
      (
        active_image_count
          between 1 and 6

        and active_video_count = 0

        and active_asset_count =
          active_image_count
      )
      or
      (
        active_video_count = 1

        and active_image_count = 0

        and active_asset_count = 1
      )
    ) then

      raise exception
        'La campaña emergente ya no tiene una composición válida.';

    end if;


    select
      count(*)

    into missing_storage_count

    from public.ad_assets a

    left join storage.objects o
      on o.bucket_id =
        a.storage_bucket

      and o.name =
        a.storage_path

    where a.campaign_id =
      p_campaign_id

      and a.is_active = true

      and (
        a.storage_bucket
          is distinct from 'ad-assets'

        or a.storage_path
          is null

        or o.id is null
      );


    if missing_storage_count <> 0 then
      raise exception
        'Uno o más archivos de la campaña emergente ya no están disponibles en Storage.';
    end if;


  end if;


  -- -------------------------------------------------------
  -- Bloquear pago.
  -- -------------------------------------------------------

  select *

  into payment_row

  from public.ad_payments p

  where p.campaign_id =
    p_campaign_id

  for update;


  if not found then
    raise exception
      'No se encontró el pago del anuncio.';
  end if;


  if payment_row.status <>
     'reported' then

    raise exception
      'El dueño todavía no ha reportado un pago pendiente de revisión.';

  end if;


  if payment_row.expected_amount_mxn <>
     campaign_row.price_mxn then

    raise exception
      'El monto del pago no coincide con el precio del anuncio.';

  end if;


  -- -------------------------------------------------------
  -- Calcular inicio real.
  -- -------------------------------------------------------

  if campaign_row.start_mode =
     'asap' then

    effective_start :=
      now();


  elsif campaign_row.start_mode =
        'scheduled' then


    if campaign_row.requested_start_at
       is null then

      raise exception
        'El anuncio programado no tiene una fecha de inicio válida.';

    end if;


    if campaign_row.requested_start_at
       <= now() then

      raise exception
        'La fecha solicitada ya pasó. El dueño debe seleccionar una nueva fecha antes de verificar el pago.';

    end if;


    effective_start :=
      campaign_row.requested_start_at;


  else

    raise exception
      'El modo de inicio del anuncio no es válido.';

  end if;


  effective_end :=
    effective_start +
    make_interval(
      days =>
        campaign_row.requested_days
    );


  -- -------------------------------------------------------
  -- Verificar pago.
  -- -------------------------------------------------------

  update public.ad_payments

  set
    status =
      'verified',

    verified_at =
      now(),

    verified_by =
      current_user_id,

    admin_notes =
      clean_notes,

    updated_at =
      now()

  where id =
    payment_row.id

  returning *
  into payment_row;


  -- -------------------------------------------------------
  -- Activar / programar.
  --
  -- IMPORTANTE:
  -- Esto cambia la campaña a status=active,
  -- pero NO modifica public.ad_settings.interstitial_enabled.
  -- =======================================================

  update public.ad_campaigns

  set
    status =
      'active'::public.ad_campaign_status,

    starts_at =
      effective_start,

    ends_at =
      effective_end,

    updated_at =
      now()

  where id =
    p_campaign_id;


  return query

  select
    payment_row.payment_reference,
    effective_start,
    effective_end;

end;
$function$;

-- El bucket compartido también admite video. Conservar cualquier límite superior.
update storage.buckets set file_size_limit = 5242880
where id = 'ad-assets' and file_size_limit < 5242880;

do $settings$
begin
  update public.ad_settings set interstitial_enabled = true where id = true;
  if not found then raise exception 'Falta la configuración de publicidad.'; end if;
end;
$settings$;
notify pgrst, 'reload schema';
commit;
