PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS email_codes (
  email TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS auth_rate_limits (
  email TEXT PRIMARY KEY,
  window_started_at INTEGER NOT NULL,
  requests INTEGER NOT NULL,
  last_requested_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS auth_tokens (
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS pairing_sessions (
  id TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL UNIQUE,
  receiver_id TEXT NOT NULL REFERENCES users(id),
  sender_id TEXT REFERENCES users(id),
  status TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS pairing_attempts (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  window_started_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS transfer_items (
  id TEXT PRIMARY KEY,
  session_id TEXT NOT NULL REFERENCES pairing_sessions(id) ON DELETE CASCADE,
  sender_id TEXT NOT NULL REFERENCES users(id),
  file_name TEXT NOT NULL,
  bytes INTEGER NOT NULL,
  storage_name TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS transfer_items_session_idx ON transfer_items(session_id, created_at);
CREATE INDEX IF NOT EXISTS pairing_sessions_expiry_idx ON pairing_sessions(expires_at);
