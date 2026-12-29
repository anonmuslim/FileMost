-- Allow a six-digit code to be reused after it has been claimed or expired.
-- The Edge Function marks expired waiting sessions as expired before creating a new code.
alter table public.transfer_sessions
  drop constraint if exists transfer_sessions_code_hash_key;

create unique index if not exists transfer_sessions_waiting_code_hash_key
  on public.transfer_sessions (code_hash)
  where status = 'waiting';

-- Supabase Free projects cap the global file size at 50 MB (decimal).
alter table public.transfer_items
  drop constraint if exists transfer_items_bytes_check;

alter table public.transfer_items
  add constraint transfer_items_bytes_check
  check (bytes >= 0 and bytes <= 50000000);

update storage.buckets
set file_size_limit = 50000000
where id = 'filemost-transfers';
