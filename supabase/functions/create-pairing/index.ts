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

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // Expired waiting codes must be released, otherwise the unique index
    // would prevent those six-digit values from ever being issued again.
    const { error: expireError } = await admin
      .from("transfer_sessions")
      .update({ status: "expired" })
      .eq("status", "waiting")
      .lte("expires_at", new Date().toISOString());
    if (expireError) throw expireError;

    for (let attempt = 0; attempt < 8; attempt++) {
      // Rejection sampling avoids modulo bias while keeping a six-digit code.
      const ceiling = Math.floor(0x1_0000_0000 / 1_000_000) * 1_000_000;
      const random = new Uint32Array(1);
      do {
        crypto.getRandomValues(random);
      } while (random[0] >= ceiling);
      const code = String(random[0] % 1_000_000).padStart(6, "0");
      const codeHash = await hashCode(code);
      const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
      const { data, error } = await admin
        .from("transfer_sessions")
        .insert({
          code_hash: codeHash,
          receiver_id: authData.user.id,
          expires_at: expiresAt,
          status: "waiting",
        })
        .select("id,expires_at")
        .single();

      if (!error && data) {
        return reply(200, {
          session_id: data.id,
          code,
          expires_at: data.expires_at,
        });
      }
      if (error?.code !== "23505") throw error;
    }
    return reply(503, { error: "Не удалось создать код. Попробуйте ещё раз." });
  } catch (error) {
    console.error("create-pairing:", error);
    return reply(500, { error: "Не удалось создать код подключения." });
  }
});
