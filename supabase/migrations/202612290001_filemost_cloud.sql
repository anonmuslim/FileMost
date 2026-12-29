-- FileMost cloud transfer schema.
-- Run this file in the Supabase SQL Editor before deploying the app.

create extension if not exists pgcrypto;

create table if not exists public.transfer_sessions (
  id uuid primary key default gen_random_uuid(),
  code_hash text not null unique,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  sender_id uuid references auth.users(id) on delete set null,
  status text not null default 'waiting'
    check (status in ('waiting', 'active', 'finished', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);

create index if not exists transfer_sessions_expiry_idx
  on public.transfer_sessions (expires_at);
create index if not exists transfer_sessions_receiver_idx
  on public.transfer_sessions (receiver_id);

create table if not exists public.transfer_items (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.transfer_sessions(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique,
  file_name text not null,
  bytes bigint not null check (bytes >= 0 and bytes <= 52428800),
  created_at timestamptz not null default now()
);

create index if not exists transfer_items_session_idx
  on public.transfer_items (session_id, created_at);

create table if not exists public.pairing_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  attempts integer not null default 0
);

alter table public.transfer_sessions enable row level security;
alter table public.transfer_items enable row level security;
alter table public.pairing_attempts enable row level security;

grant select on public.transfer_sessions to authenticated;
grant select, insert, delete on public.transfer_items to authenticated;

drop policy if exists "Participants can view their transfer sessions"
  on public.transfer_sessions;
create policy "Participants can view their transfer sessions"
  on public.transfer_sessions for select to authenticated
  using (auth.uid() = receiver_id or auth.uid() = sender_id);

drop policy if exists "Participants can view transfer items"
  on public.transfer_items;
create policy "Participants can view transfer items"
  on public.transfer_items for select to authenticated
  using (
    exists (
      select 1 from public.transfer_sessions s
      where s.id = session_id
        and (s.receiver_id = auth.uid() or s.sender_id = auth.uid())
    )
  );

drop policy if exists "Only the paired sender can add transfer metadata"
  on public.transfer_items;
create policy "Only the paired sender can add transfer metadata"
  on public.transfer_items for insert to authenticated
  with check (
    sender_id = auth.uid()
    and exists (
      select 1 from public.transfer_sessions s
      where s.id = session_id
        and s.sender_id = auth.uid()
        and s.status = 'active'
        and s.expires_at > now()
    )
  );

drop policy if exists "Receiver can remove delivered transfer metadata"
  on public.transfer_items;
create policy "Receiver can remove delivered transfer metadata"
  on public.transfer_items for delete to authenticated
  using (
    exists (
      select 1 from public.transfer_sessions s
      where s.id = session_id and s.receiver_id = auth.uid()
    )
  );

-- Atomic per-account throttling: at most 8 guesses per rolling minute.
create or replace function public.consume_pairing_attempt(p_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  current_attempt pairing_attempts%rowtype;
begin
  insert into public.pairing_attempts (user_id, window_started_at, attempts)
  values (p_user_id, now(), 1)
  on conflict (user_id) do update
    set window_started_at = case
          when pairing_attempts.window_started_at < now() - interval '1 minute'
            then now()
          else pairing_attempts.window_started_at
        end,
        attempts = case
          when pairing_attempts.window_started_at < now() - interval '1 minute'
            then 1
          else pairing_attempts.attempts + 1
        end;

  select * into current_attempt
  from public.pairing_attempts
  where user_id = p_user_id;

  return current_attempt.attempts <= 8;
end;
$$;

revoke all on function public.consume_pairing_attempt(uuid) from public, anon, authenticated;
grant execute on function public.consume_pairing_attempt(uuid) to service_role;

-- Private bucket with a 50 MiB per-file ceiling (the Supabase Free-plan limit).
insert into storage.buckets (id, name, public, file_size_limit)
values ('filemost-transfers', 'filemost-transfers', false, 52428800)
on conflict (id) do update
set public = false,
    file_size_limit = 52428800;

drop policy if exists "Paired sender can upload transfer objects" on storage.objects;
create policy "Paired sender can upload transfer objects"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'filemost-transfers'
  and (storage.foldername(name))[1] ~*
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.transfer_sessions s
    where s.id::text = (storage.foldername(name))[1]
      and s.sender_id = auth.uid()
      and s.status = 'active'
      and s.expires_at > now()
  )
);

drop policy if exists "Receiver can remove delivered transfer objects" on storage.objects;
create policy "Receiver can remove delivered transfer objects"
on storage.objects for delete to authenticated
using (
  bucket_id = 'filemost-transfers'
  and (storage.foldername(name))[1] ~*
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}
create policy "Only paired users can read transfer objects"
on storage.objects for select to authenticated
using (
  bucket_id = 'filemost-transfers'
  and (storage.foldername(name))[1] ~*
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.transfer_sessions s
    where s.id::text = (storage.foldername(name))[1]
      and (s.receiver_id = auth.uid() or s.sender_id = auth.uid())
  )
);

  and exists (
    select 1 from public.transfer_sessions s
    where s.id::text = (storage.foldername(name))[1]
      and s.receiver_id = auth.uid()
  )
);

drop policy if exists "Only paired users can read transfer objects" on storage.objects;
create policy "Only paired users can read transfer objects"
on storage.objects for select to authenticated
using (
  bucket_id = 'filemost-transfers'
  and (storage.foldername(name))[1] ~*
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.transfer_sessions s
    where s.id::text = (storage.foldername(name))[1]
      and (s.receiver_id = auth.uid() or s.sender_id = auth.uid())
  )
);
