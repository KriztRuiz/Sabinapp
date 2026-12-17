"use server";
import { createClient } from "@/lib/supabase/server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { LEGAL_ID_PATTERN } from "@/lib/legal/documents";

const path="/dashboard/perfil/estadisticas";
function returnTo(result:string,link?:string) {
  revalidatePath(path);
  redirect(path+"?result="+result+(link?"&vinculacion="+encodeURIComponent(link):""));
}
function readOffer(form:FormData) {
  const version=String(form.get("version")??"");
  const hash=String(form.get("hash")??"");
  const epoch=String(form.get("epoch")??"");
  const revision=String(form.get("revision")??"");
  if(!/^[A-Za-z0-9._-]{1,80}$/.test(version)||! /^[a-f0-9]{64}$/.test(hash)||!LEGAL_ID_PATTERN.test(epoch)||! /^(0|[1-9][0-9]{0,18})$/.test(revision)||form.get("confirmed")!=="on") return null;
  return {p_policy_version:version,p_content_sha256:hash,p_confirmed:true,p_release_epoch:epoch,p_expected_revision:revision};
}
export async function grantOwn(form:FormData) {
  const offer=readOffer(form);
  const age=String(form.get("age")??"");
  const link=String(form.get("context_link")??"");
  if(!offer||!["adult","minor"].includes(age)||(age==="minor"?!LEGAL_ID_PATTERN.test(link):link!==""))return returnTo("invalid");
  const supabase=await createClient();
  const {error}=await supabase.rpc("record_my_personal_summary_choice",{...offer,p_expected_age:age,p_expected_link_id:link||null});
  returnTo(error?"failed":"saved");
}
export async function withdrawOwn() {
  const supabase=await createClient();
  const {error}=await supabase.rpc("withdraw_my_personal_summary");
  returnTo(error?"failed":"withdrawn");
}
export async function grantGuardian(form:FormData) {
  const offer=readOffer(form);
  const link=String(form.get("link_id")??"");
  if(!offer||!LEGAL_ID_PATTERN.test(link))return returnTo("invalid");
  const supabase=await createClient();
  const {error}=await supabase.rpc("record_my_guardian_summary_choice",{...offer,p_link_id:link});
  returnTo(error?"failed":"saved",link);
}
export async function withdrawGuardian(form:FormData) {
  const link=String(form.get("link_id")??"");
  if(!LEGAL_ID_PATTERN.test(link))return returnTo("invalid");
  const supabase=await createClient();
  const {error}=await supabase.rpc("withdraw_my_guardian_summary_choice",{p_link_id:link});
  returnTo(error?"failed":"withdrawn",link);
}
