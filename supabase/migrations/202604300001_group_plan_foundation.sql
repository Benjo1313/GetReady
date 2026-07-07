-- Group plan POC foundation:
-- shared events, invite tokens, participants, push-token storage, notification queue,
-- narrow RPC boundaries, RLS, and realtime publication registration.

create extension if not exists pgcrypto with schema extensions;

create table public.shared_events (
  id uuid primary key default gen_random_uuid(),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(btrim(name)) > 0),
  arrival_time timestamptz not null,
  location text,
  latitude double precision,
  longitude double precision,
  timeline_revision int not null default 1 check (timeline_revision > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.shared_event_invites (
  id uuid primary key default gen_random_uuid(),
  shared_event_id uuid not null references public.shared_events(id) on delete cascade,
  token_hash text not null unique,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.shared_checkpoints (
  id uuid primary key default gen_random_uuid(),
  shared_event_id uuid not null references public.shared_events(id) on delete cascade,
  name text not null check (length(btrim(name)) > 0),
  start_time timestamptz not null,
  position int not null check (position >= 0),
  created_at timestamptz not null default now(),
  unique (shared_event_id, position)
);

create table public.participants (
  id uuid primary key default gen_random_uuid(),
  shared_event_id uuid not null references public.shared_events(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null check (length(btrim(display_name)) > 0),
  role text not null default 'invitee',
  sharing_tier text not null default 'status',
  status text not null default 'not_started',
  eta_arrival_time timestamptz,
  eta_updated_at timestamptz,
  last_seen_timeline_revision int,
  last_seen_at timestamptz,
  joined_at timestamptz not null default now(),
  check (role in ('host', 'invitee')),
  check (sharing_tier in ('status', 'eta', 'full')),
  check (status in ('not_started', 'on_track', 'behind', 'arrived')),
  check (sharing_tier <> 'status' or eta_arrival_time is null),
  constraint participants_shared_event_user_unique unique (shared_event_id, user_id)
);

create table public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null check (length(btrim(token)) > 0),
  platform text not null default 'ios' check (platform in ('ios')),
  environment text not null check (environment in ('sandbox', 'production')),
  bundle_id text not null check (length(btrim(bundle_id)) > 0),
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique (user_id, token)
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  shared_event_id uuid references public.shared_events(id) on delete cascade,
  kind text not null check (length(btrim(kind)) > 0),
  payload jsonb not null default '{}'::jsonb,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);

create index shared_event_invites_shared_event_id_idx on public.shared_event_invites (shared_event_id);
create index shared_checkpoints_shared_event_id_idx on public.shared_checkpoints (shared_event_id);
create index shared_checkpoints_event_position_idx on public.shared_checkpoints (shared_event_id, position);
create index participants_shared_event_id_idx on public.participants (shared_event_id);
create unique index participants_one_invitee_per_event
  on public.participants (shared_event_id)
  where role = 'invitee';
create index push_tokens_user_id_idx on public.push_tokens (user_id);
create index notifications_recipient_sent_idx on public.notifications (recipient_user_id, sent_at);

create or replace function public.group_invite_token_hash(invite_token text)
returns text
language sql
immutable
strict
set search_path = public, extensions
as $$
  select encode(digest(invite_token, 'sha256'), 'hex')
$$;

create or replace function public.current_user_is_permanent()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null
    and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) is false
$$;

create or replace function public.is_shared_event_host(event_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.shared_events e
    where e.id = event_id
      and e.host_user_id = auth.uid()
  )
$$;

create or replace function public.is_shared_event_participant(event_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.participants p
    where p.shared_event_id = event_id
      and p.user_id = auth.uid()
  )
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.bump_shared_event_timeline_revision()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.timeline_revision = old.timeline_revision
    and (
      new.name is distinct from old.name
      or new.arrival_time is distinct from old.arrival_time
      or new.location is distinct from old.location
      or new.latitude is distinct from old.latitude
      or new.longitude is distinct from old.longitude
    )
  then
    new.timeline_revision = old.timeline_revision + 1;
  end if;

  return new;
end;
$$;

create or replace function public.bump_checkpoint_timeline_revision()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  target_event_id uuid;
begin
  target_event_id := coalesce(new.shared_event_id, old.shared_event_id);

  update public.shared_events
  set timeline_revision = timeline_revision + 1,
      updated_at = now()
  where id = target_event_id;

  return null;
end;
$$;

create trigger shared_events_bump_timeline_revision
before update on public.shared_events
for each row
execute function public.bump_shared_event_timeline_revision();

create trigger shared_events_touch_updated_at
before update on public.shared_events
for each row
execute function public.touch_updated_at();

create trigger shared_checkpoints_bump_timeline_revision
after insert or update or delete on public.shared_checkpoints
for each row
execute function public.bump_checkpoint_timeline_revision();

alter table public.shared_events enable row level security;
alter table public.shared_event_invites enable row level security;
alter table public.shared_checkpoints enable row level security;
alter table public.participants enable row level security;
alter table public.push_tokens enable row level security;
alter table public.notifications enable row level security;

create policy shared_events_host_all
on public.shared_events
for all
using (host_user_id = auth.uid())
with check (
  host_user_id = auth.uid()
  and public.current_user_is_permanent()
);

create policy shared_events_participant_read
on public.shared_events
for select
using (public.is_shared_event_participant(id));

create policy shared_checkpoints_host_all
on public.shared_checkpoints
for all
using (public.is_shared_event_host(shared_event_id))
with check (public.is_shared_event_host(shared_event_id));

create policy shared_checkpoints_participant_read
on public.shared_checkpoints
for select
using (public.is_shared_event_participant(shared_event_id));

create policy shared_event_invites_host_all
on public.shared_event_invites
for all
using (public.is_shared_event_host(shared_event_id))
with check (public.is_shared_event_host(shared_event_id));

create policy participants_self_or_host_read
on public.participants
for select
using (
  user_id = auth.uid()
  or public.is_shared_event_host(shared_event_id)
);

create policy participants_host_self_insert
on public.participants
for insert
with check (
  user_id = auth.uid()
  and role = 'host'
  and public.is_shared_event_host(shared_event_id)
);

create policy push_tokens_owner_all
on public.push_tokens
for all
using (user_id = auth.uid())
with check (user_id = auth.uid());

create policy notifications_recipient_read
on public.notifications
for select
using (recipient_user_id = auth.uid());

create or replace function public.preview_group_invite(invite_token text)
returns table (
  shared_event_id uuid,
  event_name text,
  host_display_name text,
  arrival_time timestamptz,
  location text
)
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
begin
  if invite_token is null or length(btrim(invite_token)) < 32 then
    raise exception 'invalid_invite_token' using errcode = '22023';
  end if;

  return query
    select e.id,
           e.name,
           coalesce(host_participant.display_name, 'Host') as host_display_name,
           e.arrival_time,
           e.location
    from public.shared_event_invites i
    join public.shared_events e on e.id = i.shared_event_id
    left join public.participants host_participant
      on host_participant.shared_event_id = e.id
     and host_participant.role = 'host'
    where i.token_hash = public.group_invite_token_hash(invite_token)
      and i.revoked_at is null
      and e.arrival_time >= now()
    limit 1;
end;
$$;

create or replace function public.create_group_invite(
  p_shared_event_id uuid,
  p_invite_token text
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  inserted_invite_id uuid;
begin
  if not public.is_shared_event_host(p_shared_event_id) then
    raise exception 'not_shared_event_host' using errcode = '42501';
  end if;

  if p_invite_token is null or length(btrim(p_invite_token)) < 32 then
    raise exception 'invalid_invite_token' using errcode = '22023';
  end if;

  insert into public.shared_event_invites (shared_event_id, token_hash)
  values (p_shared_event_id, public.group_invite_token_hash(p_invite_token))
  returning id into inserted_invite_id;

  return inserted_invite_id;
end;
$$;

create or replace function public.revoke_group_invite(p_invite_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.shared_event_invites i
  set revoked_at = now()
  where i.id = p_invite_id
    and public.is_shared_event_host(i.shared_event_id);

  if not found then
    raise exception 'invite_not_found_or_forbidden' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.accept_group_invite(
  invite_token text,
  display_name text,
  sharing_tier text default 'status'
)
returns table (
  participant_id uuid,
  shared_event_id uuid,
  event_name text,
  arrival_time timestamptz,
  location text,
  latitude double precision,
  longitude double precision,
  timeline_revision int,
  participant_role text,
  participant_sharing_tier text,
  participant_status text
)
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  current_user_id uuid := auth.uid();
  target_event public.shared_events%rowtype;
  trimmed_display_name text := btrim(display_name);
  normalized_sharing_tier text := coalesce(sharing_tier, 'status');
  target_participant public.participants%rowtype;
begin
  if current_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  if invite_token is null or length(btrim(invite_token)) < 32 then
    raise exception 'invalid_invite_token' using errcode = '22023';
  end if;

  if trimmed_display_name is null or length(trimmed_display_name) = 0 then
    raise exception 'display_name_required' using errcode = '22023';
  end if;

  if normalized_sharing_tier not in ('status', 'eta') then
    raise exception 'invalid_sharing_tier' using errcode = '22023';
  end if;

  select e.*
  into target_event
  from public.shared_event_invites i
  join public.shared_events e on e.id = i.shared_event_id
  where i.token_hash = public.group_invite_token_hash(invite_token)
    and i.revoked_at is null
    and e.arrival_time >= now()
  limit 1;

  if target_event.id is null then
    raise exception 'invite_not_found_or_expired' using errcode = '22023';
  end if;

  if target_event.host_user_id = current_user_id then
    raise exception 'host_cannot_accept_own_invite' using errcode = '22023';
  end if;

  if exists (
    select 1
    from public.participants p
    where p.shared_event_id = target_event.id
      and p.role = 'invitee'
      and p.user_id <> current_user_id
  ) then
    raise exception 'invite_already_accepted' using errcode = '23505';
  end if;

  insert into public.participants (
    shared_event_id,
    user_id,
    display_name,
    role,
    sharing_tier,
    status,
    last_seen_timeline_revision
  )
  values (
    target_event.id,
    current_user_id,
    trimmed_display_name,
    'invitee',
    normalized_sharing_tier,
    'not_started',
    target_event.timeline_revision
  )
  on conflict on constraint participants_shared_event_user_unique
  do update set
    display_name = excluded.display_name,
    sharing_tier = excluded.sharing_tier,
    eta_arrival_time = case
      when excluded.sharing_tier = 'status' then null
      else public.participants.eta_arrival_time
    end,
    eta_updated_at = case
      when excluded.sharing_tier = 'status' then null
      else public.participants.eta_updated_at
    end,
    last_seen_timeline_revision = target_event.timeline_revision
  returning * into target_participant;

  return query
    select target_participant.id,
           target_event.id,
           target_event.name,
           target_event.arrival_time,
           target_event.location,
           target_event.latitude,
           target_event.longitude,
           target_event.timeline_revision,
           target_participant.role,
           target_participant.sharing_tier,
           target_participant.status;
end;
$$;

create or replace function public.update_participant_sharing(
  p_shared_event_id uuid,
  p_sharing_tier text
)
returns public.participants
language plpgsql
security definer
set search_path = public
as $$
declare
  normalized_sharing_tier text := coalesce(p_sharing_tier, 'status');
  updated_participant public.participants%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  if normalized_sharing_tier not in ('status', 'eta') then
    raise exception 'invalid_sharing_tier' using errcode = '22023';
  end if;

  update public.participants p
  set sharing_tier = normalized_sharing_tier,
      eta_arrival_time = case when normalized_sharing_tier = 'status' then null else p.eta_arrival_time end,
      eta_updated_at = case when normalized_sharing_tier = 'status' then null else p.eta_updated_at end,
      last_seen_at = now()
  where p.shared_event_id = p_shared_event_id
    and p.user_id = auth.uid()
  returning * into updated_participant;

  if updated_participant.id is null then
    raise exception 'participant_not_found' using errcode = '22023';
  end if;

  return updated_participant;
end;
$$;

create or replace function public.update_participant_status(
  p_shared_event_id uuid,
  p_status text,
  p_eta_arrival_time timestamptz default null
)
returns public.participants
language plpgsql
security definer
set search_path = public
as $$
declare
  normalized_status text := p_status;
  updated_participant public.participants%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  if normalized_status not in ('not_started', 'on_track', 'behind', 'arrived') then
    raise exception 'invalid_status' using errcode = '22023';
  end if;

  update public.participants p
  set status = normalized_status,
      eta_arrival_time = case when p.sharing_tier = 'eta' then p_eta_arrival_time else null end,
      eta_updated_at = case
        when p.sharing_tier = 'eta' and p_eta_arrival_time is not null then now()
        when p.sharing_tier <> 'eta' then null
        else p.eta_updated_at
      end,
      last_seen_at = now()
  where p.shared_event_id = p_shared_event_id
    and p.user_id = auth.uid()
  returning * into updated_participant;

  if updated_participant.id is null then
    raise exception 'participant_not_found' using errcode = '22023';
  end if;

  return updated_participant;
end;
$$;

create or replace function public.mark_participant_arrived(p_shared_event_id uuid)
returns public.participants
language plpgsql
security definer
set search_path = public
as $$
declare
  updated_participant public.participants%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  update public.participants p
  set status = 'arrived',
      eta_arrival_time = null,
      eta_updated_at = null,
      last_seen_at = now()
  where p.shared_event_id = p_shared_event_id
    and p.user_id = auth.uid()
  returning * into updated_participant;

  if updated_participant.id is null then
    raise exception 'participant_not_found' using errcode = '22023';
  end if;

  return updated_participant;
end;
$$;

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.shared_events to authenticated;
grant select, insert, update, delete on public.shared_event_invites to authenticated;
grant select, insert, update, delete on public.shared_checkpoints to authenticated;
grant select, insert, update, delete on public.participants to authenticated;
grant select, insert, update, delete on public.push_tokens to authenticated;
grant select on public.notifications to authenticated;

grant execute on function public.preview_group_invite(text) to anon, authenticated;
grant execute on function public.create_group_invite(uuid, text) to authenticated;
grant execute on function public.revoke_group_invite(uuid) to authenticated;
grant execute on function public.accept_group_invite(text, text, text) to authenticated;
grant execute on function public.update_participant_sharing(uuid, text) to authenticated;
grant execute on function public.update_participant_status(uuid, text, timestamptz) to authenticated;
grant execute on function public.mark_participant_arrived(uuid) to authenticated;

do $$
declare
  table_name text;
begin
  foreach table_name in array array['shared_events', 'shared_checkpoints', 'participants']
  loop
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
      and not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = table_name
      )
    then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end;
$$;
