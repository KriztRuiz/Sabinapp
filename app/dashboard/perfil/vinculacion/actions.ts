"use server";
import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

export type InviteState = { code?: string; error?: string };

export async function generateInvite(): Promise<InviteState> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_my_guardian_invite");
  if (error || typeof data !== "string") return { error: "No se pudo generar el código. Revisa tu perfil, tus solicitudes y espera un minuto antes de intentar de nuevo." };
  revalidatePath("/dashboard/perfil/vinculacion");
  return { code: data };
}

const path = "/dashboard/perfil/vinculacion";

export async function requestLink(form: FormData) {
  const supabase = await createClient();
  const code = String(form.get("code") ?? "").trim().toLowerCase();
  const relationship = String(form.get("relationship") ?? "");
  if (!/^[a-f0-9]{32}$/.test(code) || !["mother","father","legal_representative"].includes(relationship) || form.get("acknowledge") !== "on") redirect(path+"?result=invalid");
  const { error } = await supabase.rpc("request_my_guardian_link",{p_code:code,p_relationship:relationship,p_acknowledged:true});
  revalidatePath(path);
  redirect(path+"?result="+(error?"invalid":"requested"));
}

export async function revokeLink(form: FormData) {
  const supabase = await createClient();
  const { error } = await supabase.rpc("revoke_my_guardian_link",{p_id:String(form.get("id")??"")});
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"revoked"));
}

export async function cancelInvite() {
  const supabase = await createClient();
  const { error } = await supabase.rpc("cancel_my_guardian_invite");
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"cancelled"));
}
