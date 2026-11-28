begin;

create or replace function public.set_owned_business_cover(
  p_business_id uuid, p_media_id uuid
)
returns table (
  previous_id uuid, previous_url text, previous_alt text,
  selected_id uuid, selected_url text, selected_alt text
)
language plpgsql
security invoker
set search_path = ''
as $$
begin
  -- Serialize cover changes for the same business.
  perform 1 from public.businesses b
  where b.id = p_business_id and b.owner_id = (select auth.uid())
  for update;
  if not found then
    raise exception 'Negocio no disponible' using errcode = '42501';
  end if;

  perform 1 from public.business_media m
  where m.business_id = p_business_id and m.id = p_media_id
  for update;
  if not found then
    raise exception 'Imagen no disponible' using errcode = 'P0002';
  end if;

  select m.id, m.url, m.alt_text into previous_id, previous_url, previous_alt
  from public.business_media m
  where m.business_id = p_business_id and m.is_cover
  order by m.id limit 1;

  update public.business_media m
  set type = 'gallery', is_cover = false, updated_at = now()
  where m.business_id = p_business_id and m.is_cover and m.id <> p_media_id;

  update public.business_media m
  set type = 'cover', is_cover = true, is_active = true, updated_at = now()
  where m.business_id = p_business_id and m.id = p_media_id
  returning m.id, m.url, m.alt_text into selected_id, selected_url, selected_alt;

  if not found or exists (
    select 1 from public.business_media m
    where m.business_id = p_business_id and m.is_cover and m.id <> p_media_id
  ) then
    raise exception 'No se pudo cambiar la portada';
  end if;
  return next;
end;
$$;

revoke all on function public.set_owned_business_cover(uuid, uuid) from public, anon;
grant execute on function public.set_owned_business_cover(uuid, uuid) to authenticated;

commit;
