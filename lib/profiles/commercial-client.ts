import "server-only";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export async function createCommercialClient() {
  const supabase = await createClient();
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) redirect("/auth/login");
  const { data, error } = await supabase.rpc("is_current_user_adult");
  if (error || data !== true) redirect("/dashboard");
  return supabase;
}
