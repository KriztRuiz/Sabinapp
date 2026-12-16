"use server";
import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

export async function reviewLink(form:FormData) {
  const supabase=await createClient();
  const id=String(form.get("id")??"");
  const decision=String(form.get("decision")??"");
  const ref=String(form.get("evidence")??"").trim();
  const {error}=await supabase.rpc("review_guardian_link",{p_id:id,p_decision:decision,p_evidence_ref:decision==="approved"?ref:null});
  const path="/dashboard/admin/usuarios/vinculaciones";
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"saved"));
}
