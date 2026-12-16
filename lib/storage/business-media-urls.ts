import "server-only";

import { createAdsAdminClient } from "@/lib/supabase/ads-admin";
import type { createClient } from "@/lib/supabase/server";

type ServerClient = Awaited<ReturnType<typeof createClient>>;
type Scope = "public" | "private";
type Source = { bucket: string | null; path: string | null };
const BUCKET = "business-media";
const SIGNED_SECONDS = 600;
const validPath = /^[0-9a-f-]{36}\/(media|items)\/[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$/i;

async function resolveBusinessMediaUrls(
  supabase: ServerClient,
  sources: Source[],
  scope: Scope,
): Promise<(string | null)[]> {
  const paths = [...new Set(sources.flatMap(({ bucket, path }) =>
    bucket === BUCKET && path && validPath.test(path) ? [path] : [],
  ))];
  if (!paths.length) return sources.map(() => null);

  // Privileged signing is restricted to paths explicitly authorized by the database.
  const client = scope === "public" ? createAdsAdminClient() : supabase;
  const urls = new Map<string, string>();
  for (let offset = 0; offset < paths.length; offset += 100) {
    const requested = paths.slice(offset, offset + 100);
    let authorized = requested;
    if (scope === "public") {
      const { data, error } = await client.rpc("get_eligible_business_media_paths", {
        p_paths: requested,
      });
      if (error) {
        console.error("Public business media authorization failed", error.code);
        continue;
      }
      const allowed = new Set(((data ?? []) as { path: string }[]).map((row) => row.path));
      authorized = requested.filter((path) => allowed.has(path));
    }
    if (!authorized.length) continue;
    const { data, error } = await client.storage.from(BUCKET)
      .createSignedUrls(authorized, SIGNED_SECONDS);
    if (error) {
      console.error("Business media signing failed", scope);
      continue;
    }
    for (const row of data ?? []) {
      if (row.path && row.signedUrl && !row.error) urls.set(row.path, row.signedUrl);
    }
  }
  return sources.map(({ bucket, path }) =>
    bucket === BUCKET && path ? urls.get(path) ?? null : null,
  );
}

export async function withBusinessPhotoUrls<T extends {
  storage_bucket: string | null;
  storage_path: string | null;
}>(supabase: ServerClient, photos: T[], scope: Scope = "public") {
  const urls = await resolveBusinessMediaUrls(supabase, photos.map((photo) => ({
    bucket: photo.storage_bucket, path: photo.storage_path,
  })), scope);
  return photos.map((photo, index) => ({ ...photo, url: urls[index] }));
}

export async function withBusinessItemImageUrls<T extends {
  image_storage_bucket: string | null;
  image_storage_path: string | null;
}>(supabase: ServerClient, items: T[], scope: Scope = "public") {
  const urls = await resolveBusinessMediaUrls(supabase, items.map((item) => ({
    bucket: item.image_storage_bucket, path: item.image_storage_path,
  })), scope);
  return items.map((item, index) => ({ ...item, image_url: urls[index] }));
}
