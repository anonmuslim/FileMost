interface Env {
  DB: D1Database;
  FILES: R2Bucket;
  APP_SECRET: string;
  RESEND_API_KEY: string;
  EMAIL_FROM: string;
  MAX_FILE_BYTES?: string;
  CODE_TTL_SECONDS?: string;
  SESSION_TTL_SECONDS?: string;
}
type User = { id: string; email: string };
type SessionRow = { id: string; receiver_id: string; sender_id: string | null; status: string; expires_at: number };
const json = (data: unknown, status = 200) => Response.json(data, { status, headers: { "Cache-Control": "no-store" } });
const fail = (status: number, error: string) => json({ error }, status);
const now = () => Math.floor(Date.now() / 1000);
const uuid = () => crypto.randomUUID();
const ttl = (env: Env, key: "CODE_TTL_SECONDS" | "SESSION_TTL_SECONDS", fallback: number) => Number(env[key] || fallback);
function randomDigits() { const a = new Uint32Array(1); crypto.getRandomValues(a); return String(a[0] % 1000000).padStart(6, "0"); }
function randomToken() { const a = new Uint8Array(32); crypto.getRandomValues(a); return btoa(String.fromCharCode(...a)).replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/g,""); }
async function hash(env: Env, purpose: string, value: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(env.APP_SECRET), { name:"HMAC", hash:"SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(purpose + ":" + value));
  return [...new Uint8Array(sig)].map(x => x.toString(16).padStart(2,"0")).join("");
}
function safeName(input: string) {
  const leaf = input.split(/[\\/]/).pop() || "file";
  const cleaned = leaf.replace(/[<>:"/\\|?*\x00-\x1F]/g, "_").trim();
  return (cleaned && cleaned !== "." && cleaned !== ".." ? cleaned : "file").slice(0,180);
}
function emailValid(input: unknown): string | null {
  if (typeof input !== "string") return null;
  const e = input.trim().toLowerCase();
  return e.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e) ? e : null;
}
async function bodyJson(req: Request): Promise<any> { try { return await req.json(); } catch { return null; } }
async function auth(req: Request, env: Env): Promise<User | null> {
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token || token.length < 32 || token.length > 256) return null;
  const tokenHash = await hash(env, "auth-token", token);
  return await env.DB.prepare("SELECT u.id,u.email FROM auth_tokens t JOIN users u ON u.id=t.user_id WHERE t.token_hash=? AND t.expires_at>?")
    .bind(tokenHash, now()).first<User>();
}
async function sendCode(env: Env, email: string, code: string) {
  const response = await fetch("https://api.resend.com/emails", {
    method:"POST",
    headers:{ "Authorization": "Bearer " + env.RESEND_API_KEY, "Content-Type":"application/json" },
    body: JSON.stringify({ from: env.EMAIL_FROM, to:[email], subject:"Ваш код FileMost", text:`Код для входа в FileMost: ${code}\n\nКод действует 10 минут. Никому его не сообщайте.` })
  });
  if (!response.ok) throw new Error("Email provider rejected the message (" + response.status + ")");
}
async function sessionFor(id: string, user: User, env: Env): Promise<SessionRow | null> {
  const s = await env.DB.prepare("SELECT id,receiver_id,sender_id,status,expires_at FROM pairing_sessions WHERE id=?").bind(id).first<SessionRow>();
  if (!s || (s.receiver_id !== user.id && s.sender_id !== user.id)) return null;
  if (s.expires_at <= now()) return null;
  return s;
}
async function handle(req: Request, env: Env): Promise<Response> {
  if (!env.APP_SECRET || env.APP_SECRET.length < 32) return fail(503, "FileMost server is not configured (APP_SECRET).");
  const url = new URL(req.url), path = url.pathname.replace(/\/$/, "") || "/", method = req.method;
  if (method === "OPTIONS") return new Response(null,{status:204});
  if (method === "GET" && path === "/health") return json({ok:true,service:"FileMost Server",api:1,platform:"cloudflare"});
  if (method === "POST" && path === "/v1/auth/request-code") {
    const b = await bodyJson(req), email = emailValid(b?.email);
    if (!email) return fail(400,"Проверьте адрес электронной почты.");
    const t = now(), old = await env.DB.prepare("SELECT window_started_at,requests,last_requested_at FROM auth_rate_limits WHERE email=?").bind(email).first<any>();
    if (old && t - old.last_requested_at < 60) return fail(429,"Запросить новый код можно через минуту.");
    if (old && t - old.window_started_at < 3600 && old.requests >= 5) return fail(429,"Слишком много писем за час. Попробуйте позже.");
    const code = randomDigits(), codeHash = await hash(env,"email-code:"+email,code), codeTtl=ttl(env,"CODE_TTL_SECONDS",600);
    await env.DB.prepare("INSERT INTO email_codes(email,code_hash,expires_at,attempts) VALUES(?,?,?,0) ON CONFLICT(email) DO UPDATE SET code_hash=excluded.code_hash,expires_at=excluded.expires_at,attempts=0").bind(email,codeHash,t+codeTtl).run();
    await env.DB.prepare("INSERT INTO auth_rate_limits(email,window_started_at,requests,last_requested_at) VALUES(?,?,1,?) ON CONFLICT(email) DO UPDATE SET requests=CASE WHEN auth_rate_limits.window_started_at<=?-3600 THEN 1 ELSE auth_rate_limits.requests+1 END,window_started_at=CASE WHEN auth_rate_limits.window_started_at<=?-3600 THEN ? ELSE auth_rate_limits.window_started_at END,last_requested_at=?")
      .bind(email,t,t,t,t,t,t,t).run();
    try { await sendCode(env,email,code); } catch { await env.DB.prepare("DELETE FROM email_codes WHERE email=?").bind(email).run(); return fail(503,"Не удалось отправить письмо. Проверьте настройки почтового сервиса."); }
    return json({ok:true,message:"Код отправлен на указанную почту.",expires_in:codeTtl});
  }
  if (method === "POST" && path === "/v1/auth/verify-code") {
    const b=await bodyJson(req), email=emailValid(b?.email), code=typeof b?.code==="string"?b.code.trim():"";
    if (!email || !/^\d{6}$/.test(code)) return fail(400,"Введите адрес почты и шестизначный код.");
    const row=await env.DB.prepare("SELECT code_hash,expires_at,attempts FROM email_codes WHERE email=?").bind(email).first<any>();
    if (!row || row.expires_at<=now() || row.attempts>=5) { await env.DB.prepare("DELETE FROM email_codes WHERE email=?").bind(email).run(); return fail(400,"Код неверный или истёк. Запросите новый."); }
    const expected=await hash(env,"email-code:"+email,code);
    if (expected!==row.code_hash) { await env.DB.prepare("UPDATE email_codes SET attempts=attempts+1 WHERE email=?").bind(email).run(); return fail(400,"Неверный код. Проверьте письмо и попробуйте ещё раз."); }
    const userId=uuid(), t=now(), token=randomToken(), tokenHash=await hash(env,"auth-token",token);
    const consumed=await env.DB.prepare("DELETE FROM email_codes WHERE email=? AND code_hash=? AND expires_at>? AND attempts<5")
      .bind(email,row.code_hash,t).run();
    if (!consumed.meta.changes) return fail(400,"Код уже использован или истёк. Запросите новый.");
    await env.DB.prepare("INSERT OR IGNORE INTO users(id,email,created_at) VALUES(?,?,?)").bind(userId,email,t).run();
    const user=await env.DB.prepare("SELECT id FROM users WHERE email=?").bind(email).first<{id:string}>();
    if (!user) return fail(500,"Не удалось создать аккаунт.");
    await env.DB.prepare("INSERT INTO auth_tokens(token_hash,user_id,expires_at,created_at) VALUES(?,?,?,?)").bind(tokenHash,user.id,t+30*86400,t).run();
    return json({token,email,user_id:user.id,expires_at:t+30*86400});
  }
  if (method === "GET" && path === "/v1/auth/me") {
    const u=await auth(req,env); return u?json({user_id:u.id,email:u.email}):fail(401,"Войдите в аккаунт или войдите снова.");
  }
  if (method === "POST" && path === "/v1/auth/logout") {
    const token=req.headers.get("Authorization")?.replace(/^Bearer\s+/i,"");
    if (token) await env.DB.prepare("DELETE FROM auth_tokens WHERE token_hash=?").bind(await hash(env,"auth-token",token)).run();
    return json({ok:true});
  }
  const user=await auth(req,env);
  if (!user) return fail(401,"Войдите в аккаунт или войдите снова.");
  if (method === "POST" && path === "/v1/pairings") {
    const t=now(), code=randomDigits(), id=uuid(), expires=t+ttl(env,"CODE_TTL_SECONDS",600);
    await env.DB.prepare("INSERT INTO pairing_sessions(id,code_hash,receiver_id,status,expires_at,created_at) VALUES(?,?,?,'waiting',?,?)")
      .bind(id,await hash(env,"pairing-code",code),user.id,expires,t).run();
    return json({session_id:id,code,expires_at:expires});
  }
  if (method === "POST" && path === "/v1/pairings/join") {
    const b=await bodyJson(req), code=typeof b?.code==="string"?b.code.trim():"";
    if (!/^\d{6}$/.test(code)) return fail(400,"Введите ровно 6 цифр.");
    const t=now();
    await env.DB.prepare("INSERT INTO pairing_attempts(user_id,window_started_at,attempts) VALUES(?,?,1) ON CONFLICT(user_id) DO UPDATE SET attempts=CASE WHEN pairing_attempts.window_started_at<=?-60 THEN 1 ELSE pairing_attempts.attempts+1 END,window_started_at=CASE WHEN pairing_attempts.window_started_at<=?-60 THEN ? ELSE pairing_attempts.window_started_at END")
      .bind(user.id,t,t,t,t).run();
    const attempts=await env.DB.prepare("SELECT attempts FROM pairing_attempts WHERE user_id=?").bind(user.id).first<{attempts:number}>();
    if ((attempts?.attempts||0)>8) return fail(429,"Слишком много попыток. Подождите минуту.");
    const s=await env.DB.prepare("SELECT id,receiver_id FROM pairing_sessions WHERE code_hash=? AND status='waiting' AND expires_at>?").bind(await hash(env,"pairing-code",code),t).first<any>();
    if (!s) return fail(404,"Код неверный, уже использован или истёк.");
    if (s.receiver_id===user.id) return fail(400,"Нельзя подключиться к собственному коду.");
    const expires=t+ttl(env,"SESSION_TTL_SECONDS",86400);
    const claimed=await env.DB.prepare("UPDATE pairing_sessions SET sender_id=?,status='active',expires_at=? WHERE id=? AND sender_id IS NULL AND status='waiting' AND expires_at>?").bind(user.id,expires,s.id,t).run();
    if (!claimed.meta.changes) return fail(409,"Этот код уже использован другим устройством.");
    return json({session_id:s.id,expires_at:expires});
  }
  const sessionMatch=path.match(/^\/v1\/sessions\/([^/]+)(?:\/items(?:\/([^/]+)(?:\/(download))?)?)?$/);
  if (sessionMatch) {
    const sessionId=decodeURIComponent(sessionMatch[1]), itemId=sessionMatch[2] ? decodeURIComponent(sessionMatch[2]) : null, download=sessionMatch[3]==="download";
    const s=await sessionFor(sessionId,user,env);
    if (!s) return fail(404,"Сеанс передачи не найден или истёк.");
    if (method==="GET" && !itemId) return json({sender_id:s.sender_id,status:s.status,expires_at:s.expires_at});
    if (method==="GET" && path.endsWith("/items")) {
      if (s.receiver_id!==user.id) return fail(403,"Получать файлы может только устройство-получатель.");
      if (s.status==="waiting") return json([]);
      const rows=await env.DB.prepare("SELECT id,file_name,bytes,created_at FROM transfer_items WHERE session_id=? ORDER BY created_at").bind(sessionId).all();
      return json(rows.results);
    }
    if (method==="POST" && path.endsWith("/items")) {
      if (s.sender_id!==user.id || s.status!=="active") return fail(403,"Это устройство не является отправителем активного сеанса.");
      const max=Number(env.MAX_FILE_BYTES||50000000);
      const len=Number(req.headers.get("Content-Length")||0);
      if (len>max) return fail(413,"Файл больше разрешенного лимита.");
      const data=await req.arrayBuffer();
      if (!data.byteLength) return fail(400,"Нельзя отправить пустой файл.");
      if (data.byteLength>max) return fail(413,"Файл больше разрешенного лимита.");
      const id=uuid(), storageName=id+".bin", fileName=safeName(url.searchParams.get("name")||"file"), created=now();
      await env.FILES.put(storageName,data,{httpMetadata:{contentType:"application/octet-stream"}});
      try { await env.DB.prepare("INSERT INTO transfer_items(id,session_id,sender_id,file_name,bytes,storage_name,created_at) VALUES(?,?,?,?,?,?,?)").bind(id,sessionId,user.id,fileName,data.byteLength,storageName,created).run(); }
      catch { await env.FILES.delete(storageName); return fail(500,"Не удалось сохранить файл."); }
      return json({id,file_name:fileName,bytes:data.byteLength,created_at:created});
    }
    if (method==="GET" && itemId && download) {
      if (s.receiver_id!==user.id || s.status!=="active") return fail(403,"Скачивать файл может только получатель.");
      const item=await env.DB.prepare("SELECT storage_name FROM transfer_items WHERE id=? AND session_id=?").bind(itemId,sessionId).first<{storage_name:string}>();
      if (!item) return fail(404,"Файл уже получен или удалён.");
      const object=await env.FILES.get(item.storage_name);
      if (!object) return fail(404,"Файл больше недоступен на сервере.");
      return new Response(object.body,{headers:{"Content-Type":"application/octet-stream","Cache-Control":"no-store"}});
    }
    if (method==="DELETE" && itemId && !download) {
      if (s.receiver_id!==user.id) return fail(403,"Удалять полученный файл может только получатель.");
      const item=await env.DB.prepare("SELECT storage_name FROM transfer_items WHERE id=? AND session_id=?").bind(itemId,sessionId).first<{storage_name:string}>();
      if (!item) return fail(404,"Файл уже удалён.");
      await env.DB.prepare("DELETE FROM transfer_items WHERE id=? AND session_id=?").bind(itemId,sessionId).run();
      await env.FILES.delete(item.storage_name);
      return json({ok:true});
    }
  }
  return fail(404,"Маршрут FileMost не найден.");
}
export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const origin=req.headers.get("Origin")||"*";
    try {
      const response=await handle(req,env);
      const headers=new Headers(response.headers);
      headers.set("Access-Control-Allow-Origin",origin);
      headers.set("Access-Control-Allow-Methods","GET,POST,DELETE,OPTIONS");
      headers.set("Access-Control-Allow-Headers","Authorization,Content-Type");
      headers.set("Vary","Origin");
      return new Response(response.body,{status:response.status,headers});
    } catch (error) {
      console.error("FileMost Worker error",error);
      return fail(500,"Внутренняя ошибка FileMost Server.");
    }
  }
};
