import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader = req.headers.get("Authorization") || "";
    const caller = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
    const { data: { user: actor }, error: actorError } = await caller.auth.getUser();
    if (actorError || !actor) return new Response(JSON.stringify({ error: "Unauthorised" }), { status: 401, headers: { ...cors, "Content-Type": "application/json" } });
    const admin = createClient(url, service);
    const { data: profile } = await admin.from("profiles").select("role,active").eq("id", actor.id).single();
    if (!profile || profile.role !== "admin" || !profile.active) return new Response(JSON.stringify({ error: "Admin access required" }), { status: 403, headers: { ...cors, "Content-Type": "application/json" } });
    const body = await req.json();
    const { email, password, full_name, role, team_id } = body;
    if (!email || !password || !full_name || !["team_leader","team_member"].includes(role) || !team_id) throw new Error("Provide email, password, full_name, valid team role and team_id.");
    const { data: created, error: createError } = await admin.auth.admin.createUser({ email, password, email_confirm: true });
    if (createError) throw createError;
    const { error: profileError } = await admin.from("profiles").insert({ id: created.user.id, full_name, role, team_id, active: true });
    if (profileError) { await admin.auth.admin.deleteUser(created.user.id); throw profileError; }
    return new Response(JSON.stringify({ user_id: created.user.id, email }), { status: 200, headers: { ...cors, "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message || "Request failed" }), { status: 400, headers: { ...cors, "Content-Type": "application/json" } });
  }
});