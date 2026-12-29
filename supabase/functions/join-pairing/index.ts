import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function hashCode(code: string): Promise<string> {
  const pepper = Deno.env.get("PAIRING_CODE_PEPPER");
  if (!pepper) throw new Error("PAIRING_CODE_PEPPER is not configured");
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(pepper),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(code),
  );
  return Array.from(new Uint8Array(signature))
    .map((value) => value.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return reply(405, { error: "Method not allowed" });

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authorization = request.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return reply(401, { error: "Войдите в аккаунт." });
    }

    const authClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser();
    if (authError || !authData.user) return reply(401, { error: "Сессия недействительна." });

    const body = await request.json().catch(() => ({}));
    const code = String(body.code ?? "").replace(/\s+/g, "");
    if (!/^\d{6}$/.test(code)) return reply(400, { error: "Введите ровно 6 цифр." });

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: allowed, error: limitError } = await admin.rpc(
      "consume_pairing_attempt",
      { p_user_id: authData.user.id },
    );
    if (limitError) throw limitError;
    if (allowed !== true) return reply(429, { error: "Слишком много попыток. Подождите минуту." });

    const codeHash = await hashCode(code);
    const { data: session, error: lookupError } = await admin
      .from("transfer_sessions")
      .select("id,receiver_id,sender_id,expires_at,status")
      .eq("code_hash", codeHash)
      .eq("status", "waiting")
      .gt("expires_at", new Date().toISOString())
      .maybeSingle();

    if (lookupError) throw lookupError;
    if (!session) return reply(404, { error: "Код неверный, уже использован или истёк." });
    if (session.receiver_id === authData.user.id) {
      return reply(400, { error: "Нельзя подключиться к собственному коду." });
    }

    const { data: paired, error: updateError } = await admin
      .from("transfer_sessions")
      .update({
        sender_id: authData.user.id,
        status: "active",
        // The six-digit code expires in 10 minutes; the paired transfer then gets 24 hours.
        expires_at: new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString(),
      })
      .eq("id", session.id)
      .is("sender_id", null)
      .eq("status", "waiting")
      .select("id,expires_at")
      .maybeSingle();

    if (updateError) throw updateError;
    if (!paired) return reply(409, { error: "Этот код уже использован другим устройством." });

    return reply(200, {
      session_id: paired.id,
      expires_at: paired.expires_at,
    });
  } catch (error) {
    console.error("join-pairing:", error);
    return reply(500, { error: "Не удалось подключиться по этому коду." });
  }
});
