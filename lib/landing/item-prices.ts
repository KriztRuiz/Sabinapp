import type { createClient } from "@/lib/supabase/server";

type SupabaseServerClient = Awaited<ReturnType<typeof createClient>>;
type PriceRow = { id: string; price: number | string | null };

export async function withItemPrices<T extends { id: string }>(
  supabase: SupabaseServerClient,
  items: T[],
  scope: "public" | "private" = "public",
): Promise<(T & { price: number | null })[]> {
  if (items.length === 0) return [];
  const prices = new Map<string, number | null>();
  const ids = [...new Set(items.map((item) => item.id))];
  const rpc = scope === "private"
    ? "get_private_business_item_prices"
    : "get_public_business_item_prices";
  for (let offset = 0; offset < ids.length; offset += 1000) {
    const { data, error } = await supabase.rpc(rpc, {
      p_item_ids: ids.slice(offset, offset + 1000),
    });
    if (error) {
      if (scope === "private") throw new Error("No se pudieron consultar los precios privados.");
      console.error("Public item prices unavailable", error.code);
      continue;
    }
    for (const row of (data ?? []) as PriceRow[]) {
      const price = row.price === null ? null : Number(row.price);
      prices.set(row.id, price !== null && Number.isFinite(price) ? price : null);
    }
  }
  if (scope === "private" && ids.some((id) => !prices.has(id))) {
    throw new Error("No se pudieron consultar todos los precios privados.");
  }
  return items.map((item) => ({ ...item, price: prices.get(item.id) ?? null }));
}
