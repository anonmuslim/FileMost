use axum::{
    body::Body,
    extract::{Path, Query, State},
    http::{header, HeaderMap, StatusCode},
    response::{IntoResponse, Response},
    routing::{delete, get, post},
    Json, Router,
};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use futures_util::StreamExt;
use hmac::{Hmac, Mac};
use lettre::{
    message::Mailbox,
    transport::smtp::{authentication::Credentials, AsyncSmtpTransport},
    AsyncTransport, Message, Tokio1Executor,
};
use rand::{rngs::OsRng, Rng, RngCore};
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use sqlx::{
    sqlite::{SqliteConnectOptions, SqliteJournalMode, SqlitePoolOptions},
    Row, SqlitePool,
};
use std::{
    env,
    net::SocketAddr,
    path::{Path as FsPath, PathBuf},
    str::FromStr,
    time::{SystemTime, UNIX_EPOCH},
};
use subtle::ConstantTimeEq;
use tokio::{fs, io::AsyncWriteExt, net::TcpListener, time::{sleep, Duration}};
use tokio_util::io::ReaderStream;
use tower_http::{cors::CorsLayer, limit::RequestBodyLimitLayer};
use uuid::Uuid;

type HmacSha256 = Hmac<Sha256>;

#[derive(Clone)]
struct AppState {
    db: SqlitePool,
    secret: String,
    storage: PathBuf,
    max_file_bytes: usize,
}

#[derive(Debug)]
struct ApiError {
    status: StatusCode,
    message: String,
}

impl ApiError {
    fn new(status: StatusCode, message: impl Into<String>) -> Self {
        Self { status, message: message.into() }
    }
    fn bad(message: impl Into<String>) -> Self { Self::new(StatusCode::BAD_REQUEST, message) }
    fn unauthorized() -> Self {
        Self::new(StatusCode::UNAUTHORIZED, "Войдите в аккаунт или войдите снова.")
    }
    fn forbidden(message: impl Into<String>) -> Self { Self::new(StatusCode::FORBIDDEN, message) }
    fn missing(message: impl Into<String>) -> Self { Self::new(StatusCode::NOT_FOUND, message) }
    fn limited(message: impl Into<String>) -> Self { Self::new(StatusCode::TOO_MANY_REQUESTS, message) }
    fn unavailable(message: impl Into<String>) -> Self { Self::new(StatusCode::SERVICE_UNAVAILABLE, message) }
    fn internal() -> Self { Self::new(StatusCode::INTERNAL_SERVER_ERROR, "Внутренняя ошибка FileMost Server.") }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (self.status, Json(serde_json::json!({ "error": self.message }))).into_response()
    }
}

#[derive(Clone)]
struct User {
    id: String,
    email: String,
}

#[derive(Deserialize)]
struct EmailRequest { email: String }

#[derive(Deserialize)]
struct VerifyCodeRequest { email: String, code: String }

#[derive(Serialize)]
struct SessionResponse {
    session_id: String,
    code: String,
    expires_at: i64,
}

#[derive(Deserialize)]
struct JoinPairingRequest { code: String }

#[derive(Deserialize)]
struct UploadQuery { name: Option<String> }

#[derive(Serialize)]
struct TransferItem {
    id: String,
    file_name: String,
    bytes: i64,
    created_at: i64,
}

fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_secs() as i64
}

fn keyed_hash(secret: &str, purpose: &str, value: &str) -> String {
    let mut mac = HmacSha256::new_from_slice(secret.as_bytes()).expect("HMAC accepts any key size");
    mac.update(purpose.as_bytes());
    mac.update(b":");
    mac.update(value.as_bytes());
    hex::encode(mac.finalize().into_bytes())
}

fn random_token() -> String {
    let mut bytes = [0u8; 32];
    let mut rng = OsRng;
    rng.fill_bytes(&mut bytes);
    URL_SAFE_NO_PAD.encode(bytes)
}

fn random_code() -> String {
    let mut rng = OsRng;
    format!("{:06}", rng.gen_range(0..1_000_000u32))
}

fn safe_filename(input: &str) -> String {
    let leaf = input.rsplit(['/', '\\']).next().unwrap_or("file");
    let cleaned: String = leaf.chars()
        .map(|c| if c.is_control() || "<>:\"/\\|?*".contains(c) { '_' } else { c })
        .collect();
    let trimmed = cleaned.trim();
    let value = if trimmed.is_empty() || trimmed == "." || trimmed == ".." { "file" } else { trimmed };
    value.chars().take(180).collect()
}

fn parse_email(value: &str) -> Result<String, ApiError> {
    let email = value.trim().to_ascii_lowercase();
    if email.len() > 254 || !email.contains('@') || email.starts_with('@') || email.ends_with('@') {
        return Err(ApiError::bad("Проверьте адрес электронной почты."));
    }
    let parts: Vec<&str> = email.split('@').collect();
    if parts.len() != 2 || parts[0].is_empty() || !parts[1].contains('.') {
        return Err(ApiError::bad("Проверьте адрес электронной почты."));
    }
    Ok(email)
}

async fn authenticate(state: &AppState, headers: &HeaderMap) -> Result<User, ApiError> {
    let value = headers.get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .ok_or_else(ApiError::unauthorized)?;
    if value.len() < 32 || value.len() > 256 { return Err(ApiError::unauthorized()); }
    let digest = keyed_hash(&state.secret, "auth-token", value);
    let row = sqlx::query(
        "SELECT u.id, u.email FROM auth_tokens t JOIN users u ON u.id=t.user_id WHERE t.token_hash=? AND t.expires_at>?"
    ).bind(digest).bind(now()).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?;
    let row = row.ok_or_else(ApiError::unauthorized)?;
    Ok(User { id: row.try_get("id").map_err(|_| ApiError::internal())?, email: row.try_get("email").map_err(|_| ApiError::internal())? })
}

async fn health(State(state): State<AppState>) -> Json<serde_json::Value> {
    Json(serde_json::json!({
        "ok": true,
        "service": "FileMost Server",
        "version": env!("CARGO_PKG_VERSION"),
        "api": 1,
        "max_file_bytes": state.max_file_bytes
    }))
}

async fn request_email_code(
    State(state): State<AppState>,
    Json(body): Json<EmailRequest>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let email = parse_email(&body.email)?;
    let timestamp = now();

    if let Some(row) = sqlx::query("SELECT window_started_at, requests, last_requested_at FROM auth_rate_limits WHERE email=?")
        .bind(&email).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())? {
        let window: i64 = row.try_get("window_started_at").map_err(|_| ApiError::internal())?;
        let requests: i64 = row.try_get("requests").map_err(|_| ApiError::internal())?;
        let last: i64 = row.try_get("last_requested_at").map_err(|_| ApiError::internal())?;
        if timestamp - last < 60 {
            return Err(ApiError::limited("Запросить новый код можно через минуту."));
        }
        if timestamp - window < 3600 && requests >= 5 {
            return Err(ApiError::limited("Слишком много писем за час. Попробуйте позже."));
        }
    }

    let code = random_code();
    let code_hash = keyed_hash(&state.secret, &format!("email-code:{email}"), &code);
    sqlx::query("DELETE FROM email_codes WHERE email=?").bind(&email).execute(&state.db).await.map_err(|_| ApiError::internal())?;
    sqlx::query("INSERT INTO email_codes(email, code_hash, expires_at, attempts) VALUES(?,?,?,0)")
        .bind(&email).bind(code_hash).bind(timestamp + 600).execute(&state.db).await.map_err(|_| ApiError::internal())?;
    sqlx::query(
        "INSERT INTO auth_rate_limits(email,window_started_at,requests,last_requested_at) VALUES(?,?,1,?) \
         ON CONFLICT(email) DO UPDATE SET \
         requests=CASE WHEN auth_rate_limits.window_started_at<=?-3600 THEN 1 ELSE auth_rate_limits.requests+1 END, \
         window_started_at=CASE WHEN auth_rate_limits.window_started_at<=?-3600 THEN ? ELSE auth_rate_limits.window_started_at END, \
         last_requested_at=?"
    ).bind(&email).bind(timestamp).bind(timestamp).bind(timestamp).bind(timestamp).bind(timestamp).bind(timestamp)
    .execute(&state.db).await.map_err(|_| ApiError::internal())?;

    if let Err(error) = send_email_code(&email, &code).await {
        tracing::error!("SMTP delivery failed: {error:#}");
        let _ = sqlx::query("DELETE FROM email_codes WHERE email=?").bind(&email).execute(&state.db).await;
        return Err(ApiError::unavailable("Не настроена отправка почты. Администратор должен проверить SMTP на сервере."));
    }

    Ok(Json(serde_json::json!({
        "ok": true,
        "message": "Код отправлен на указанную почту.",
        "expires_in": 600
    })))
}

fn parse_mailbox(value: &str) -> anyhow::Result<Mailbox> {
    // env UIs sometimes wrap values in quotes; lettre rejects "Name <addr>" as-is.
    let cleaned = value.trim().trim_matches(|c: char| c == '"' || c == '\'' || c.is_whitespace());
    cleaned.parse().map_err(|_| anyhow::anyhow!("expected user@example.com or Name <user@example.com>"))
}

async fn send_email_code(email: &str, code: &str) -> anyhow::Result<()> {
    let host = env::var("SMTP_HOST")?;
    let port: u16 = env::var("SMTP_PORT").unwrap_or_else(|_| "587".into()).parse()?;
    let username = env::var("SMTP_USERNAME")?;
    let password = env::var("SMTP_PASSWORD")?;
    let from = parse_mailbox(&env::var("SMTP_FROM")?)
        .map_err(|e| anyhow::anyhow!("SMTP_FROM is invalid: {e}"))?;
    let to = parse_mailbox(email)
        .map_err(|e| anyhow::anyhow!("recipient email is invalid: {e}"))?;
    let message = Message::builder()
        .from(from)
        .to(to)
        .subject("Ваш код FileMost")
        .body(format!(
            "Код для входа в FileMost: {code}\n\nКод действует 10 минут. Никому его не сообщайте."
        ))?;
    let mailer = if port == 465 {
        AsyncSmtpTransport::<Tokio1Executor>::relay(&host)?
    } else {
        AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&host)?
    }
    .port(port)
    .credentials(Credentials::new(username, password))
    .build();
    mailer.send(message).await?;
    Ok(())
}

async fn verify_email_code(
    State(state): State<AppState>,
    Json(body): Json<VerifyCodeRequest>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let email = parse_email(&body.email)?;
    let code = body.code.trim();
    if code.len() != 6 || !code.chars().all(|c| c.is_ascii_digit()) {
        return Err(ApiError::bad("Введите шестизначный код из письма."));
    }
    let timestamp = now();
    let row = sqlx::query("SELECT code_hash, expires_at, attempts FROM email_codes WHERE email=?")
        .bind(&email).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::bad("Код неверный или истёк. Запросите новый."))?;
    let saved_hash: String = row.try_get("code_hash").map_err(|_| ApiError::internal())?;
    let expires_at: i64 = row.try_get("expires_at").map_err(|_| ApiError::internal())?;
    let attempts: i64 = row.try_get("attempts").map_err(|_| ApiError::internal())?;
    if expires_at <= timestamp || attempts >= 5 {
        let _ = sqlx::query("DELETE FROM email_codes WHERE email=?").bind(&email).execute(&state.db).await;
        return Err(ApiError::bad("Код неверный или истёк. Запросите новый."));
    }
    let expected = keyed_hash(&state.secret, &format!("email-code:{email}"), code);
    let valid = expected.as_bytes().ct_eq(saved_hash.as_bytes()).unwrap_u8() == 1;
    if !valid {
        sqlx::query("UPDATE email_codes SET attempts=attempts+1 WHERE email=?")
            .bind(&email).execute(&state.db).await.map_err(|_| ApiError::internal())?;
        return Err(ApiError::bad("Неверный код. Проверьте письмо и попробуйте ещё раз."));
    }

    let mut tx = state.db.begin().await.map_err(|_| ApiError::internal())?;
    let removed = sqlx::query("DELETE FROM email_codes WHERE email=? AND code_hash=?")
        .bind(&email).bind(&saved_hash).execute(&mut *tx).await.map_err(|_| ApiError::internal())?;
    if removed.rows_affected() != 1 {
        return Err(ApiError::bad("Код уже использован. Запросите новый."));
    }
    let user_id = Uuid::new_v4().to_string();
    sqlx::query("INSERT OR IGNORE INTO users(id,email,created_at) VALUES(?,?,?)")
        .bind(&user_id).bind(&email).bind(timestamp).execute(&mut *tx).await.map_err(|_| ApiError::internal())?;
    let user = sqlx::query("SELECT id FROM users WHERE email=?").bind(&email)
        .fetch_one(&mut *tx).await.map_err(|_| ApiError::internal())?;
    let user_id: String = user.try_get("id").map_err(|_| ApiError::internal())?;
    let token = random_token();
    let token_hash = keyed_hash(&state.secret, "auth-token", &token);
    let expires_at = timestamp + 30 * 24 * 60 * 60;
    sqlx::query("INSERT INTO auth_tokens(token_hash,user_id,expires_at,created_at) VALUES(?,?,?,?)")
        .bind(token_hash).bind(&user_id).bind(expires_at).bind(timestamp)
        .execute(&mut *tx).await.map_err(|_| ApiError::internal())?;
    tx.commit().await.map_err(|_| ApiError::internal())?;

    Ok(Json(serde_json::json!({
        "token": token,
        "email": email,
        "user_id": user_id,
        "expires_at": expires_at
    })))
}

async fn me(State(state): State<AppState>, headers: HeaderMap) -> Result<Json<serde_json::Value>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    Ok(Json(serde_json::json!({ "user_id": user.id, "email": user.email })))
}

async fn logout(State(state): State<AppState>, headers: HeaderMap) -> Result<Json<serde_json::Value>, ApiError> {
    let value = headers.get(header::AUTHORIZATION).and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer ")).ok_or_else(ApiError::unauthorized)?;
    let token_hash = keyed_hash(&state.secret, "auth-token", value);
    sqlx::query("DELETE FROM auth_tokens WHERE token_hash=?").bind(token_hash)
        .execute(&state.db).await.map_err(|_| ApiError::internal())?;
    Ok(Json(serde_json::json!({ "ok": true })))
}

async fn create_pairing(State(state): State<AppState>, headers: HeaderMap) -> Result<Json<SessionResponse>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let timestamp = now();
    for _ in 0..10 {
        let code = random_code();
        let code_hash = keyed_hash(&state.secret, "pairing-code", &code);
        let id = Uuid::new_v4().to_string();
        let expires_at = timestamp + 600;
        let result = sqlx::query("INSERT INTO pairing_sessions(id,code_hash,receiver_id,status,expires_at,created_at) VALUES(?,?,?,'waiting',?,?)")
            .bind(&id).bind(&code_hash).bind(&user.id).bind(expires_at).bind(timestamp)
            .execute(&state.db).await;
        match result {
            Ok(_) => return Ok(Json(SessionResponse { session_id: id, code, expires_at })),
            Err(error) if error.to_string().contains("UNIQUE") => continue,
            Err(error) => { tracing::error!("Failed to create pairing: {error}"); return Err(ApiError::internal()); }
        }
    }
    Err(ApiError::unavailable("Не удалось создать код. Попробуйте ещё раз."))
}

async fn join_pairing(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<JoinPairingRequest>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let code = body.code.trim();
    if code.len() != 6 || !code.chars().all(|c| c.is_ascii_digit()) {
        return Err(ApiError::bad("Введите ровно 6 цифр."));
    }
    let timestamp = now();
    sqlx::query(
        "INSERT INTO pairing_attempts(user_id,window_started_at,attempts) VALUES(?,?,1) \
         ON CONFLICT(user_id) DO UPDATE SET \
         attempts=CASE WHEN pairing_attempts.window_started_at<=?-60 THEN 1 ELSE pairing_attempts.attempts+1 END, \
         window_started_at=CASE WHEN pairing_attempts.window_started_at<=?-60 THEN ? ELSE pairing_attempts.window_started_at END"
    ).bind(&user.id).bind(timestamp).bind(timestamp).bind(timestamp).bind(timestamp)
    .execute(&state.db).await.map_err(|_| ApiError::internal())?;
    let attempts: i64 = sqlx::query("SELECT attempts FROM pairing_attempts WHERE user_id=?")
        .bind(&user.id).fetch_one(&state.db).await.map_err(|_| ApiError::internal())?
        .try_get("attempts").map_err(|_| ApiError::internal())?;
    if attempts > 8 { return Err(ApiError::limited("Слишком много попыток. Подождите минуту.")); }

    let code_hash = keyed_hash(&state.secret, "pairing-code", code);
    let session = sqlx::query("SELECT id, receiver_id FROM pairing_sessions WHERE code_hash=? AND status='waiting' AND expires_at>?")
        .bind(code_hash).bind(timestamp).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Код неверный, уже использован или истёк."))?;
    let id: String = session.try_get("id").map_err(|_| ApiError::internal())?;
    // The same account may be signed in on several devices and pair with itself.
    let expires_at = timestamp + 24 * 60 * 60;
    let updated = sqlx::query("UPDATE pairing_sessions SET sender_id=?, status='active', expires_at=? WHERE id=? AND sender_id IS NULL AND status='waiting' AND expires_at>?")
        .bind(&user.id).bind(expires_at).bind(&id).bind(timestamp)
        .execute(&state.db).await.map_err(|_| ApiError::internal())?;
    if updated.rows_affected() != 1 {
        return Err(ApiError::new(StatusCode::CONFLICT, "Этот код уже использован другим устройством."));
    }
    Ok(Json(serde_json::json!({ "session_id": id, "expires_at": expires_at })))
}

async fn get_session(
    State(state): State<AppState>,
    Path(session_id): Path<String>,
    headers: HeaderMap,
) -> Result<Json<serde_json::Value>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let row = sqlx::query("SELECT receiver_id,sender_id,status,expires_at FROM pairing_sessions WHERE id=?")
        .bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Сеанс передачи не найден или истёк."))?;
    let receiver_id: String = row.try_get("receiver_id").map_err(|_| ApiError::internal())?;
    let sender_id: Option<String> = row.try_get("sender_id").map_err(|_| ApiError::internal())?;
    let status: String = row.try_get("status").map_err(|_| ApiError::internal())?;
    let expires_at: i64 = row.try_get("expires_at").map_err(|_| ApiError::internal())?;
    if user.id != receiver_id && sender_id.as_deref() != Some(&user.id) {
        return Err(ApiError::forbidden("У вас нет доступа к этому сеансу."));
    }
    if expires_at <= now() || status == "expired" {
        return Err(ApiError::missing("Сеанс передачи истёк."));
    }
    Ok(Json(serde_json::json!({
        "sender_id": sender_id,
        "status": status,
        "expires_at": expires_at
    })))
}

async fn list_items(
    State(state): State<AppState>,
    Path(session_id): Path<String>,
    headers: HeaderMap,
) -> Result<Json<Vec<TransferItem>>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let session = sqlx::query("SELECT receiver_id,expires_at,status FROM pairing_sessions WHERE id=?")
        .bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Сеанс передачи не найден."))?;
    let receiver_id: String = session.try_get("receiver_id").map_err(|_| ApiError::internal())?;
    let expires_at: i64 = session.try_get("expires_at").map_err(|_| ApiError::internal())?;
    let status: String = session.try_get("status").map_err(|_| ApiError::internal())?;
    if user.id != receiver_id { return Err(ApiError::forbidden("Получать файлы может только устройство-получатель.")); }
    if expires_at <= now() || (status != "active" && status != "waiting") {
        return Err(ApiError::missing("Сеанс передачи истёк."));
    }
    // The receiver polls before a sender joins. Return an empty queue while the
    // pairing code is waiting rather than making the client show a false error.
    if status == "waiting" { return Ok(Json(Vec::new())); }
    let rows = sqlx::query("SELECT id,file_name,bytes,created_at FROM transfer_items WHERE session_id=? ORDER BY created_at")
        .bind(&session_id).fetch_all(&state.db).await.map_err(|_| ApiError::internal())?;
    let mut items = Vec::with_capacity(rows.len());
    for row in rows {
        items.push(TransferItem {
            id: row.try_get("id").map_err(|_| ApiError::internal())?,
            file_name: row.try_get("file_name").map_err(|_| ApiError::internal())?,
            bytes: row.try_get("bytes").map_err(|_| ApiError::internal())?,
            created_at: row.try_get("created_at").map_err(|_| ApiError::internal())?,
        });
    }
    Ok(Json(items))
}

async fn upload_item(
    State(state): State<AppState>,
    Path(session_id): Path<String>,
    Query(query): Query<UploadQuery>,
    headers: HeaderMap,
    body: Body,
) -> Result<Json<TransferItem>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let session = sqlx::query("SELECT sender_id,expires_at,status FROM pairing_sessions WHERE id=?")
        .bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Сеанс передачи не найден."))?;
    let sender_id: Option<String> = session.try_get("sender_id").map_err(|_| ApiError::internal())?;
    let expires_at: i64 = session.try_get("expires_at").map_err(|_| ApiError::internal())?;
    let status: String = session.try_get("status").map_err(|_| ApiError::internal())?;
    if sender_id.as_deref() != Some(&user.id) || status != "active" || expires_at <= now() {
        return Err(ApiError::forbidden("Это устройство не является отправителем активного сеанса."));
    }
    let file_name = safe_filename(query.name.as_deref().unwrap_or("file"));
    let id = Uuid::new_v4().to_string();
    let storage_name = format!("{id}.bin");
    let path = state.storage.join(&storage_name);

    let mut file = fs::File::create(&path).await.map_err(|_| ApiError::internal())?;
    let mut stream = body.into_data_stream();
    let mut total = 0usize;
    let too_large = || ApiError::new(
        StatusCode::PAYLOAD_TOO_LARGE,
        format!("Файл больше разрешённого лимита ({} МБ).", state.max_file_bytes / (1024 * 1024)),
    );
    while let Some(chunk) = stream.next().await {
        let chunk = match chunk {
            Ok(chunk) => chunk,
            Err(_) => {
                let _ = fs::remove_file(&path).await;
                return Err(ApiError::bad("Не удалось принять файл. Повторите отправку."));
            }
        };
        total += chunk.len();
        if total > state.max_file_bytes {
            drop(file);
            let _ = fs::remove_file(&path).await;
            return Err(too_large());
        }
        if let Err(_) = file.write_all(&chunk).await {
            let _ = fs::remove_file(&path).await;
            return Err(ApiError::internal());
        }
    }
    if let Err(_) = file.flush().await {
        let _ = fs::remove_file(&path).await;
        return Err(ApiError::internal());
    }
    drop(file);
    if total == 0 {
        let _ = fs::remove_file(&path).await;
        return Err(ApiError::bad("Нельзя отправить пустой файл."));
    }
    let timestamp = now();
    let result = sqlx::query("INSERT INTO transfer_items(id,session_id,sender_id,file_name,bytes,storage_name,created_at) VALUES(?,?,?,?,?,?,?)")
        .bind(&id).bind(&session_id).bind(&user.id).bind(&file_name)
        .bind(total as i64).bind(&storage_name).bind(timestamp)
        .execute(&state.db).await;
    if result.is_err() {
        let _ = fs::remove_file(&path).await;
        return Err(ApiError::internal());
    }
    Ok(Json(TransferItem {
        id,
        file_name,
        bytes: total as i64,
        created_at: timestamp,
    }))
}

async fn download_item(
    State(state): State<AppState>,
    Path((session_id, item_id)): Path<(String, String)>,
    headers: HeaderMap,
) -> Result<Response, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let session = sqlx::query("SELECT receiver_id,expires_at,status FROM pairing_sessions WHERE id=?")
        .bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Сеанс передачи не найден."))?;
    let receiver_id: String = session.try_get("receiver_id").map_err(|_| ApiError::internal())?;
    let expires_at: i64 = session.try_get("expires_at").map_err(|_| ApiError::internal())?;
    let status: String = session.try_get("status").map_err(|_| ApiError::internal())?;
    if user.id != receiver_id { return Err(ApiError::forbidden("Скачивать файл может только получатель.")); }
    if status != "active" || expires_at <= now() { return Err(ApiError::missing("Сеанс передачи истёк.")); }
    let item = sqlx::query("SELECT storage_name FROM transfer_items WHERE id=? AND session_id=?")
        .bind(&item_id).bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Файл уже получен или удалён."))?;
    let storage_name: String = item.try_get("storage_name").map_err(|_| ApiError::internal())?;
    let file = fs::File::open(state.storage.join(storage_name)).await
        .map_err(|_| ApiError::missing("Файл больше недоступен на сервере."))?;
    let length = file.metadata().await.map_err(|_| ApiError::internal())?.len();
    Ok(Response::builder()
        .status(StatusCode::OK)
        .header(header::CONTENT_TYPE, "application/octet-stream")
        .header(header::CONTENT_LENGTH, length)
        .header(header::CACHE_CONTROL, "no-store")
        .body(Body::from_stream(ReaderStream::new(file)))
        .map_err(|_| ApiError::internal())?)
}

async fn delete_item(
    State(state): State<AppState>,
    Path((session_id, item_id)): Path<(String, String)>,
    headers: HeaderMap,
) -> Result<Json<serde_json::Value>, ApiError> {
    let user = authenticate(&state, &headers).await?;
    let session = sqlx::query("SELECT receiver_id FROM pairing_sessions WHERE id=?")
        .bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Сеанс передачи не найден."))?;
    let receiver_id: String = session.try_get("receiver_id").map_err(|_| ApiError::internal())?;
    if user.id != receiver_id { return Err(ApiError::forbidden("Удалять полученный файл может только получатель.")); }
    let item = sqlx::query("SELECT storage_name FROM transfer_items WHERE id=? AND session_id=?")
        .bind(&item_id).bind(&session_id).fetch_optional(&state.db).await.map_err(|_| ApiError::internal())?
        .ok_or_else(|| ApiError::missing("Файл уже удалён."))?;
    let storage_name: String = item.try_get("storage_name").map_err(|_| ApiError::internal())?;
    sqlx::query("DELETE FROM transfer_items WHERE id=? AND session_id=?")
        .bind(&item_id).bind(&session_id).execute(&state.db).await.map_err(|_| ApiError::internal())?;
    let _ = fs::remove_file(state.storage.join(storage_name)).await;
    Ok(Json(serde_json::json!({ "ok": true })))
}

async fn cleanup_loop(state: AppState) {
    loop {
        cleanup_once(&state).await;
        sleep(Duration::from_secs(3600)).await;
    }
}

async fn cleanup_once(state: &AppState) {
    let timestamp = now();
    if let Ok(rows) = sqlx::query(
        "SELECT i.storage_name FROM transfer_items i JOIN pairing_sessions s ON s.id=i.session_id WHERE s.expires_at<=?"
    ).bind(timestamp).fetch_all(&state.db).await {
        for row in rows {
            if let Ok(name) = row.try_get::<String, _>("storage_name") {
                let _ = fs::remove_file(state.storage.join(name)).await;
            }
        }
    }
    let _ = sqlx::query("DELETE FROM pairing_sessions WHERE expires_at<=?").bind(timestamp).execute(&state.db).await;
    let _ = sqlx::query("DELETE FROM email_codes WHERE expires_at<=?").bind(timestamp).execute(&state.db).await;
    let _ = sqlx::query("DELETE FROM auth_tokens WHERE expires_at<=?").bind(timestamp).execute(&state.db).await;
}

const SCHEMA: &[&str] = &[
    "CREATE TABLE IF NOT EXISTS users(id TEXT PRIMARY KEY,email TEXT NOT NULL UNIQUE,created_at INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS email_codes(email TEXT PRIMARY KEY,code_hash TEXT NOT NULL,expires_at INTEGER NOT NULL,attempts INTEGER NOT NULL DEFAULT 0)",
    "CREATE TABLE IF NOT EXISTS auth_rate_limits(email TEXT PRIMARY KEY,window_started_at INTEGER NOT NULL,requests INTEGER NOT NULL,last_requested_at INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS auth_tokens(token_hash TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,expires_at INTEGER NOT NULL,created_at INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS pairing_sessions(id TEXT PRIMARY KEY,code_hash TEXT NOT NULL UNIQUE,receiver_id TEXT NOT NULL REFERENCES users(id),sender_id TEXT REFERENCES users(id),status TEXT NOT NULL,expires_at INTEGER NOT NULL,created_at INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS pairing_attempts(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,window_started_at INTEGER NOT NULL,attempts INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS transfer_items(id TEXT PRIMARY KEY,session_id TEXT NOT NULL REFERENCES pairing_sessions(id) ON DELETE CASCADE,sender_id TEXT NOT NULL REFERENCES users(id),file_name TEXT NOT NULL,bytes INTEGER NOT NULL,storage_name TEXT NOT NULL UNIQUE,created_at INTEGER NOT NULL)",
    "CREATE INDEX IF NOT EXISTS transfer_items_session_idx ON transfer_items(session_id,created_at)",
    "CREATE INDEX IF NOT EXISTS pairing_sessions_expiry_idx ON pairing_sessions(expires_at)",
];

fn create_app(state: AppState) -> Router {
    let body_limit = state.max_file_bytes + 64 * 1024;
    Router::new()
        .route("/health", get(health))
        .route("/v1/auth/request-code", post(request_email_code))
        .route("/v1/auth/verify-code", post(verify_email_code))
        .route("/v1/auth/me", get(me))
        .route("/v1/auth/logout", post(logout))
        .route("/v1/pairings", post(create_pairing))
        .route("/v1/pairings/join", post(join_pairing))
        .route("/v1/sessions/:session_id", get(get_session))
        .route("/v1/sessions/:session_id/items", get(list_items).post(upload_item))
        .route("/v1/sessions/:session_id/items/:item_id/download", get(download_item))
        .route("/v1/sessions/:session_id/items/:item_id", delete(delete_item))
        .layer(RequestBodyLimitLayer::new(body_limit))
        .layer(CorsLayer::new())
        .with_state(state)
}

const DEFAULT_MAX_FILE_BYTES: usize = 1024 * 1024 * 1024;
// 50000000 was the old default; deployments that still carry it get the new limit.
const LEGACY_MAX_FILE_BYTES: usize = 50_000_000;

fn max_file_bytes_from_env(raw: Option<&str>) -> anyhow::Result<usize> {
    let Some(text) = raw else { return Ok(DEFAULT_MAX_FILE_BYTES); };
    let value: usize = text.trim().parse()?;
    Ok(if value == LEGACY_MAX_FILE_BYTES { DEFAULT_MAX_FILE_BYTES } else { value })
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(env::var("RUST_LOG").unwrap_or_else(|_| "filemost_server=info,tower_http=info".into()))
        .init();

    let secret = env::var("APP_SECRET").map_err(|_| anyhow::anyhow!("APP_SECRET must be set"))?;
    if secret.len() < 32 { anyhow::bail!("APP_SECRET must contain at least 32 characters"); }
    let db_path = env::var("DATABASE_PATH").unwrap_or_else(|_| "/data/filemost.sqlite".into());
    let storage = PathBuf::from(env::var("STORAGE_PATH").unwrap_or_else(|_| "/data/files".into()));
    fs::create_dir_all(&storage).await?;
    if let Some(parent) = FsPath::new(&db_path).parent() {
        if !parent.as_os_str().is_empty() { fs::create_dir_all(parent).await?; }
    }

    let options = SqliteConnectOptions::from_str(&format!("sqlite://{db_path}"))?
        .create_if_missing(true)
        .foreign_keys(true)
        .journal_mode(SqliteJournalMode::Wal);
    let db = SqlitePoolOptions::new().max_connections(10).connect_with(options).await?;
    for statement in SCHEMA { sqlx::query(statement).execute(&db).await?; }

    let state = AppState {
        db,
        secret,
        storage,
        max_file_bytes: max_file_bytes_from_env(env::var("MAX_FILE_BYTES").ok().as_deref())?,
    };
    tokio::spawn(cleanup_loop(state.clone()));

    let app = create_app(state);

    // Railway injects PORT; docker-compose sets BIND explicitly.
    let bind = env::var("BIND").unwrap_or_else(|_| {
        format!("0.0.0.0:{}", env::var("PORT").unwrap_or_else(|_| "8080".into()))
    });
    let address: SocketAddr = bind.parse()?;
    let listener = TcpListener::bind(address).await?;
    tracing::info!("FileMost Server listening on {address}");
    axum::serve(listener, app).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::to_bytes;
    use axum::http::Request;
    use tower::ServiceExt;

    async fn test_state() -> (AppState, PathBuf) {
        let dir = std::env::temp_dir().join(format!("filemost-test-{}", Uuid::new_v4()));
        std::fs::create_dir_all(dir.join("files")).unwrap();
        let db_path = dir.join("filemost.sqlite");
        let options = SqliteConnectOptions::from_str(&format!("sqlite://{}", db_path.display()))
            .unwrap()
            .create_if_missing(true)
            .foreign_keys(true)
            .journal_mode(SqliteJournalMode::Wal);
        let db = SqlitePoolOptions::new().max_connections(4).connect_with(options).await.unwrap();
        for statement in SCHEMA {
            sqlx::query(statement).execute(&db).await.unwrap();
        }
        let state = AppState {
            db,
            secret: "test-secret-at-least-32-characters-long".into(),
            storage: dir.join("files"),
            max_file_bytes: 1000,
        };
        (state, dir)
    }

    async fn seed_user(state: &AppState, email: &str, code: &str) -> String {
        sqlx::query("INSERT INTO email_codes(email,code_hash,expires_at,attempts) VALUES(?,?,?,0)")
            .bind(email)
            .bind(keyed_hash(&state.secret, &format!("email-code:{email}"), code))
            .bind(now() + 600)
            .execute(&state.db)
            .await
            .unwrap();
        let body = serde_json::json!({ "email": email, "code": code }).to_string();
        let response = create_app(state.clone())
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri("/v1/auth/verify-code")
                    .header(header::CONTENT_TYPE, "application/json")
                    .body(Body::from(body))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
        let data: serde_json::Value =
            serde_json::from_slice(&to_bytes(response.into_body(), 4096).await.unwrap()).unwrap();
        data["token"].as_str().unwrap().to_string()
    }

    #[test]
    fn filenames_are_safe() {
        assert_eq!(safe_filename(r"..\private\bad?.txt"), "bad_.txt");
        assert_eq!(safe_filename(""), "file");
        assert_eq!(safe_filename(&"a".repeat(220)).len(), 180);
    }
    #[test]
    fn tokens_are_random_and_hashes_are_scoped() {
        let a = random_token();
        let b = random_token();
        assert_ne!(a, b);
        assert_ne!(keyed_hash("secret", "a", "value"), keyed_hash("secret", "b", "value"));
    }
    #[test]
    fn emails_are_validated() {
        assert_eq!(parse_email(" User@Example.COM ").unwrap(), "user@example.com");
        assert!(parse_email("not-an-email").is_err());
        assert!(parse_email("@example.com").is_err());
    }
    #[test]
    fn mailboxes_tolerate_quotes_and_display_names() {
        assert_eq!(parse_mailbox("FileMost <user@gmail.com>").unwrap().email.to_string(), "user@gmail.com");
        assert_eq!(parse_mailbox("\"FileMost <user@gmail.com>\"").unwrap().email.to_string(), "user@gmail.com");
        assert_eq!(parse_mailbox("'user@gmail.com'").unwrap().email.to_string(), "user@gmail.com");
        assert!(parse_mailbox("FileMost <user@gmail.com").is_err());
    }

    #[test]
    fn file_limit_defaults_and_migrates_old_default() {
        assert_eq!(max_file_bytes_from_env(None).unwrap(), DEFAULT_MAX_FILE_BYTES);
        assert_eq!(max_file_bytes_from_env(Some("50000000")).unwrap(), DEFAULT_MAX_FILE_BYTES);
        assert_eq!(max_file_bytes_from_env(Some(" 104857600 ")).unwrap(), 104_857_600);
        assert!(max_file_bytes_from_env(Some("abc")).is_err());
    }

    #[tokio::test]
    async fn auth_pairing_and_file_transfer_round_trip() {
        let (state, dir) = test_state().await;
        let app = create_app(state.clone());
        let receiver_token = seed_user(&state, "receiver@example.com", "123456").await;
        let sender_token = seed_user(&state, "sender@example.com", "654321").await;

        let pairing = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri("/v1/pairings")
                    .header(header::AUTHORIZATION, format!("Bearer {receiver_token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(pairing.status(), StatusCode::OK);
        let pairing: serde_json::Value =
            serde_json::from_slice(&to_bytes(pairing.into_body(), 4096).await.unwrap()).unwrap();
        let session_id = pairing["session_id"].as_str().unwrap();
        let code = pairing["code"].as_str().unwrap().to_string();
        assert_eq!(code.len(), 6);

        let joined = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri("/v1/pairings/join")
                    .header(header::AUTHORIZATION, format!("Bearer {sender_token}"))
                    .header(header::CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::json!({ "code": code }).to_string()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(joined.status(), StatusCode::OK);

        let payload = b"hello filemost".to_vec();
        let upload = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/v1/sessions/{session_id}/items?name=hello.txt"))
                    .header(header::AUTHORIZATION, format!("Bearer {sender_token}"))
                    .body(Body::from(payload.clone()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(upload.status(), StatusCode::OK);
        let item: serde_json::Value =
            serde_json::from_slice(&to_bytes(upload.into_body(), 4096).await.unwrap()).unwrap();
        let item_id = item["id"].as_str().unwrap().to_string();
        assert_eq!(item["file_name"], "hello.txt");
        assert_eq!(item["bytes"], payload.len() as i64);

        let items_uri = format!("/v1/sessions/{session_id}/items");
        let wrong_role = app.clone()
            .oneshot(
                Request::builder()
                    .uri(&items_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {sender_token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(wrong_role.status(), StatusCode::FORBIDDEN);

        let listed = app.clone()
            .oneshot(
                Request::builder()
                    .uri(&items_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {receiver_token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(listed.status(), StatusCode::OK);
        let listed: serde_json::Value =
            serde_json::from_slice(&to_bytes(listed.into_body(), 4096).await.unwrap()).unwrap();
        assert_eq!(listed.as_array().unwrap().len(), 1);

        let download_uri = format!("/v1/sessions/{session_id}/items/{item_id}/download");
        let downloaded = app.clone()
            .oneshot(
                Request::builder()
                    .uri(&download_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {receiver_token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(downloaded.status(), StatusCode::OK);
        assert_eq!(to_bytes(downloaded.into_body(), 2048).await.unwrap().as_ref(), payload.as_slice());

        let delete_uri = format!("/v1/sessions/{session_id}/items/{item_id}");
        let deleted = app.clone()
            .oneshot(
                Request::builder()
                    .method("DELETE")
                    .uri(&delete_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {receiver_token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(deleted.status(), StatusCode::OK);
        let storage_name = sqlx::query("SELECT storage_name FROM transfer_items WHERE id=?")
            .bind(&item_id)
            .fetch_optional(&state.db)
            .await
            .unwrap();
        assert!(storage_name.is_none());
        let remaining: Vec<_> = std::fs::read_dir(dir.join("files")).unwrap().collect();
        assert!(remaining.is_empty());

        let oversized = app
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(&items_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {sender_token}"))
                    .body(Body::from(vec![0u8; 1001]))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(oversized.status(), StatusCode::PAYLOAD_TOO_LARGE);
    }

    #[tokio::test]
    async fn same_account_can_pair_and_transfer_between_devices() {
        let (state, _dir) = test_state().await;
        let app = create_app(state.clone());
        let token = seed_user(&state, "same@example.com", "123456").await;

        let created = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri("/v1/pairings")
                    .header(header::AUTHORIZATION, format!("Bearer {token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(created.status(), StatusCode::OK);
        let created_body: serde_json::Value =
            serde_json::from_slice(&to_bytes(created.into_body(), 4096).await.unwrap()).unwrap();
        let code = created_body["code"].as_str().unwrap().to_string();
        let session_id = created_body["session_id"].as_str().unwrap().to_string();

        let joined = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri("/v1/pairings/join")
                    .header(header::AUTHORIZATION, format!("Bearer {token}"))
                    .header(header::CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::json!({ "code": code }).to_string()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(joined.status(), StatusCode::OK);

        let upload_uri = format!("/v1/sessions/{session_id}/items?name=payload.bin");
        let uploaded = app.clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(&upload_uri)
                    .header(header::AUTHORIZATION, format!("Bearer {token}"))
                    .body(Body::from(vec![7u8; 900]))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(uploaded.status(), StatusCode::OK);
        let item: serde_json::Value =
            serde_json::from_slice(&to_bytes(uploaded.into_body(), 4096).await.unwrap()).unwrap();
        let item_id = item["id"].as_str().unwrap();

        let download = app
            .oneshot(
                Request::builder()
                    .method("GET")
                    .uri(format!("/v1/sessions/{session_id}/items/{item_id}/download"))
                    .header(header::AUTHORIZATION, format!("Bearer {token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(download.status(), StatusCode::OK);
        assert_eq!(to_bytes(download.into_body(), 2048).await.unwrap().len(), 900);
    }

    #[tokio::test]
    async fn cleanup_removes_expired_session_files() {
        let (state, _dir) = test_state().await;
        let old = now() - 10;
        sqlx::query("INSERT INTO users(id,email,created_at) VALUES('u1','old@example.com',?)")
            .bind(old).execute(&state.db).await.unwrap();
        sqlx::query("INSERT INTO pairing_sessions(id,code_hash,receiver_id,status,expires_at,created_at) VALUES('s1','h','u1','active',?,?)")
            .bind(old).bind(old).execute(&state.db).await.unwrap();
        sqlx::query("INSERT INTO transfer_items(id,session_id,sender_id,file_name,bytes,storage_name,created_at) VALUES('i1','s1','u1','old.txt',3,'old.bin',?)")
            .bind(old).execute(&state.db).await.unwrap();
        let path = state.storage.join("old.bin");
        fs::write(&path, b"old").await.unwrap();

        cleanup_once(&state).await;

        assert!(!path.exists());
        let sessions: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM pairing_sessions")
            .fetch_one(&state.db).await.unwrap();
        let items: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM transfer_items")
            .fetch_one(&state.db).await.unwrap();
        assert_eq!((sessions, items), (0, 0));
    }
}
