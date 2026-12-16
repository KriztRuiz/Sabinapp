"use server";
import { createClient } from "@/lib/supabase/server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { LEGAL_ID_PATTERN } from "@/lib/legal/documents";
import { PRIVACY_REQUEST_KINDS } from "@/lib/legal/privacy-requests";

const path="/dashboard/perfil/privacidad";
export async function createRequest(form:FormData) {
  const id=String(form.get("client_id")??"");
  const kind=String(form.get("kind")??"");
  const description=String(form.get("description")??"").trim();
  if(!LEGAL_ID_PATTERN.test(id)||!PRIVACY_REQUEST_KINDS.some(([key])=>key===kind)||description.length<10||description.length>1200)redirect(path+"?result=invalid");
  const supabase=await createClient();
  const {data,error}=await supabase.rpc("create_my_privacy_request",{p_client_request_id:id,p_request_kind:kind,p_description:description});
  revalidatePath(path);
  redirect(error||typeof data!=="string"?path+"?result=failed":path+"?result=received&solicitud="+data);
}
export async function provideInformation(form:FormData) {
  const id=String(form.get("id")??"");
  const message=String(form.get("message")??"").trim();
  if(!LEGAL_ID_PATTERN.test(id)||message.length<10||message.length>1200)redirect(path+"?result=invalid");
  const supabase=await createClient();
  const {error}=await supabase.rpc("add_my_privacy_request_information",{p_id:id,p_message:message});
  revalidatePath(path);
  redirect(path+"?result="+(error?"failed":"updated")+"&solicitud="+id);
}
