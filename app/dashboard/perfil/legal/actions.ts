"use server";
import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { LEGAL_ID_PATTERN } from "@/lib/legal/documents";

const path = "/dashboard/perfil/legal";

export async function recordLegalReceipt(form: FormData) {
  const id = String(form.get("document_id") ?? "");
  const hash = String(form.get("content_sha256") ?? "");
  if (!LEGAL_ID_PATTERN.test(id) || !/^[a-f0-9]{64}$/.test(hash) || form.get("confirmed") !== "on") {
    redirect(path+"?result=invalid");
  }
  const supabase = await createClient();
  const {error} = await supabase.rpc("record_my_legal_receipt",{
    p_document_id:id,p_content_sha256:hash,p_confirmed:true
  });
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"saved"));
}
