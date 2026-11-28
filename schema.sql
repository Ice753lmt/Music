-- MUSIC FILL | Supabase PostgreSQL schema
-- Chạy toàn bộ trong Supabase > SQL Editor.
-- Trước khi dùng: Authentication > Providers > Email > tắt Confirm email.
-- Tạo 3 public buckets: avatars, covers, audios (đã có thể tạo bằng SQL bên dưới).

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nickname text not null default 'Người nghe',
  username_id text not null unique,
  email text,
  avatar_url text,
  role text not null default 'user' check (role in ('user','admin')),
  is_suspended boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.songs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  artist text not null,
  genres text[] not null check (cardinality(genres) between 1 and 3),
  description text,
  audio_url text not null,
  cover_url text,
  play_count bigint not null default 0 check (play_count >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);

create table if not exists public.playlists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(user_id, song_id)
);

create index if not exists songs_created_at_idx on public.songs(created_at desc);
create index if not exists songs_user_id_idx on public.songs(user_id);
create index if not exists songs_genres_idx on public.songs using gin(genres);
create index if not exists playlists_user_idx on public.playlists(user_id, created_at desc);
create index if not exists follows_follower_idx on public.follows(follower_id);

create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = public
as $$ select exists(select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'); $$;

create or replace function public.is_active_user()
returns boolean language sql stable security definer
set search_path = public
as $$ select exists(select 1 from public.profiles p where p.id = auth.uid() and p.is_suspended = false); $$;

-- Tự tạo profile khi đăng ký. Username được chuẩn hóa có @ ở đầu.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare v_username text;
begin
  v_username := lower(trim(coalesce(new.raw_user_meta_data->>'username_id', '@user_' || substr(new.id::text,1,8))));
  if left(v_username,1) <> '@' then v_username := '@' || v_username; end if;
  insert into public.profiles(id,nickname,username_id,email,avatar_url)
  values(new.id,coalesce(nullif(trim(new.raw_user_meta_data->>'nickname'),''),'Người nghe'),
    v_username,new.email,nullif(new.raw_user_meta_data->>'avatar_url',''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_music_fill on auth.users;
create trigger on_auth_user_created_music_fill
after insert on auth.users for each row execute procedure public.handle_new_user();

-- Không cho người dùng tự nâng role hoặc tự gỡ khóa qua update profile.
create or replace function public.guard_profile_privileges()
returns trigger language plpgsql
as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.role := old.role;
    new.is_suspended := old.is_suspended;
    new.email := old.email;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_profile_privileges_trigger on public.profiles;
create trigger guard_profile_privileges_trigger before update on public.profiles
for each row execute function public.guard_profile_privileges();

create or replace function public.increment_song_play(p_song_id uuid)
returns bigint language plpgsql security definer
set search_path = public
as $$
declare v_count bigint;
begin
  if auth.uid() is null or not public.is_active_user() then raise exception 'Not authorized'; end if;
  update public.songs set play_count = play_count + 1 where id = p_song_id returning play_count into v_count;
  if v_count is null then raise exception 'Song not found'; end if;
  return v_count;
end;
$$;

alter table public.profiles enable row level security;
alter table public.songs enable row level security;
alter table public.follows enable row level security;
alter table public.playlists enable row level security;

drop policy if exists "profiles readable" on public.profiles;
create policy "profiles readable" on public.profiles for select to authenticated
using (is_suspended = false or id = auth.uid() or public.is_admin());
drop policy if exists "profile owner update" on public.profiles;
create policy "profile owner update" on public.profiles for update to authenticated
using (id = auth.uid() or public.is_admin())
with check (id = auth.uid() or public.is_admin());
drop policy if exists "profile admin update" on public.profiles;
create policy "profile admin update" on public.profiles for update to authenticated
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "songs public read" on public.songs;
create policy "songs public read" on public.songs for select to authenticated
using (exists(select 1 from public.profiles p where p.id = user_id and p.is_suspended = false) or public.is_admin());
drop policy if exists "song owner insert" on public.songs;
create policy "song owner insert" on public.songs for insert to authenticated
with check (user_id = auth.uid() and public.is_active_user());
drop policy if exists "song owner delete" on public.songs;
create policy "song owner delete" on public.songs for delete to authenticated
using (user_id = auth.uid() or public.is_admin());
drop policy if exists "song owner update" on public.songs;
create policy "song owner update" on public.songs for update to authenticated
using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "follows readable" on public.follows;
create policy "follows readable" on public.follows for select to authenticated
using (follower_id = auth.uid() or following_id = auth.uid() or public.is_admin());
drop policy if exists "follow self insert" on public.follows;
create policy "follow self insert" on public.follows for insert to authenticated
with check (follower_id = auth.uid() and public.is_active_user() and follower_id <> following_id);
drop policy if exists "follow self delete" on public.follows;
create policy "follow self delete" on public.follows for delete to authenticated
using (follower_id = auth.uid() or public.is_admin());

drop policy if exists "playlist own read" on public.playlists;
create policy "playlist own read" on public.playlists for select to authenticated
using (user_id = auth.uid() or public.is_admin());
drop policy if exists "playlist own insert" on public.playlists;
create policy "playlist own insert" on public.playlists for insert to authenticated
with check (user_id = auth.uid() and public.is_active_user());
drop policy if exists "playlist own delete" on public.playlists;
create policy "playlist own delete" on public.playlists for delete to authenticated
using (user_id = auth.uid() or public.is_admin());

grant usage on schema public to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.songs to authenticated;
grant select, insert, delete on public.follows to authenticated;
grant select, insert, delete on public.playlists to authenticated;
grant execute on function public.increment_song_play(uuid) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Storage buckets public để trình phát có thể tải file.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('avatars','avatars',true,5242880,array['image/jpeg','image/png','image/webp','image/avif']),
 ('covers','covers',true,10485760,array['image/jpeg','image/png','image/webp','image/avif']),
 ('audios','audios',true,52428800,array['audio/mpeg','audio/wav','audio/mp4','audio/x-m4a','video/mp4','video/quicktime','application/octet-stream'])
on conflict (id) do update set public = true;

drop policy if exists "public read music files" on storage.objects;
create policy "public read music files" on storage.objects for select to public
using (bucket_id in ('avatars','covers','audios'));

drop policy if exists "user upload own music files" on storage.objects;
create policy "user upload own music files" on storage.objects for insert to authenticated
with check (bucket_id in ('avatars','covers','audios') and (storage.foldername(name))[1] = auth.uid()::text and public.is_active_user());

drop policy if exists "user delete own music files" on storage.objects;
create policy "user delete own music files" on storage.objects for delete to authenticated
using ((bucket_id in ('avatars','covers','audios') and (storage.foldername(name))[1] = auth.uid()::text) or public.is_admin());

-- Sau khi đăng ký tài khoản đầu tiên, chạy thủ công một lần:
-- update public.profiles set role = 'admin' where username_id = '@ten_admin_cua_ban';
-- Không cho phép nâng quyền admin từ giao diện người dùng.
