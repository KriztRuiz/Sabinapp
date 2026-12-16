"use server";
import { createClient } from "@/lib/supabase/server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { LEGAL_ID_PATTERN } from "@/lib/legal/documents";

const path="/dashboard/admin/usuarios/privacidad";
export async function triageRequest(form:FormData) {
  const id=String(form.get("id")??"");
  const action=String(form.get("action")??"");
  const message=String(form.get("message")??"").trim();
  const page=String(form.get("page")??"1");
  if(!LEGAL_ID_PATTERN.test(id)||!["review","request_information"].includes(action)||message.length>1200)redirect(path+"?result=failed");
  const supabase=await createClient();
  const {error}=await supabase.rpc("triage_privacy_request",{p_id:id,p_action:action,p_message:message||null});
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"saved")+"&page="+encodeURIComponent(page)+"&solicitud="+id);
}
