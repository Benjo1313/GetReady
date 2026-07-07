begin;

create extension if not exists pgtap with schema extensions;

select plan(17);

create schema if not exists tests;

create or replace function tests.authenticate_as(
  user_id uuid,
  is_anonymous boolean default false
)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claim.sub', user_id::text, true);
  perform set_config(
    'request.jwt.claims',
    jsonb_build_object(
      'sub', user_id::text,
      'role', 'authenticated',
      'is_anonymous', is_anonymous
    )::text,
    true
  );
  set local role authenticated;
end;
$$;

create or replace function tests.authenticate_anon_role()
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
end;
$$;

create or replace function tests.reset_auth()
returns void
language plpgsql
as $$
begin
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{}', true);
end;
$$;

create or replace function tests.throws_security_error(sql text)
returns boolean
language plpgsql
as $$
begin
  execute sql;
  return false;
exception
  when insufficient_privilege then
    return true;
  when others then
    if sqlerrm ilike '%row-level security%' or sqlstate in ('42501', '23505', '22023') then
      return true;
    end if;
    raise;
end;
$$;

grant usage on schema tests to anon, authenticated;
grant execute on all functions in schema tests to anon, authenticated;

select tests.reset_auth();

insert into auth.users (
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000001',
    'authenticated',
    'authenticated',
    'host@example.test',
    '',
    now(),
    '{"provider":"apple","providers":["apple"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000000002',
    'authenticated',
    'authenticated',
    'guest@example.test',
    '',
    now(),
    '{"provider":"anonymous","providers":["anonymous"]}'::jsonb,
    '{"is_anonymous":true}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000000003',
    'authenticated',
    'authenticated',
    'other@example.test',
    '',
    now(),
    '{"provider":"anonymous","providers":["anonymous"]}'::jsonb,
    '{"is_anonymous":true}'::jsonb,
    now(),
    now()
  );

select tests.authenticate_as('00000000-0000-0000-0000-000000000001', false);

insert into public.shared_events (
  id,
  host_user_id,
  name,
  arrival_time,
  location
)
values (
  '10000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001',
  'Dinner downtown',
  now() + interval '2 hours',
  'North Star Cafe'
);

select ok(
  exists (
    select 1
    from public.shared_events
    where id = '10000000-0000-0000-0000-000000000001'
  ),
  'permanent host can create and read a shared event'
);

insert into public.participants (
  id,
  shared_event_id,
  user_id,
  display_name,
  role,
  sharing_tier,
  status,
  last_seen_timeline_revision
)
values (
  '20000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001',
  'Ben',
  'host',
  'status',
  'on_track',
  1
);

select is(
  public.create_group_invite(
    '10000000-0000-0000-0000-000000000001',
    'host-generated-token-00000000000000000001'
  ) is not null,
  true,
  'host can create a hashed invite through RPC'
);

select is(
  count(*)::int,
  1,
  'host can read own invite rows'
)
from public.shared_event_invites;

select tests.authenticate_as('00000000-0000-0000-0000-000000000002', true);

select ok(
  tests.throws_security_error($sql$
    insert into public.shared_events (host_user_id, name, arrival_time)
    values (
      '00000000-0000-0000-0000-000000000002',
      'Anonymous hosted event',
      now() + interval '1 hour'
    )
  $sql$),
  'anonymous users cannot host shared events'
);

select is(
  count(*)::int,
  0,
  'invitee cannot directly select invite rows'
)
from public.shared_event_invites;

select tests.authenticate_anon_role();

select is(
  count(*)::int,
  1,
  'unauthenticated users can preview a valid invite through the narrow RPC'
)
from public.preview_group_invite('host-generated-token-00000000000000000001');

select is(
  host_display_name,
  'Ben',
  'invite preview returns host display name without exposing invite rows'
)
from public.preview_group_invite('host-generated-token-00000000000000000001');

select tests.authenticate_as('00000000-0000-0000-0000-000000000002', true);

select is(
  participant_role,
  'invitee',
  'authenticated anonymous guest can accept invite through RPC'
)
from public.accept_group_invite(
  'host-generated-token-00000000000000000001',
  'Alex',
  'status'
);

select is(
  count(*)::int,
  1,
  'participant can read the accepted shared event'
)
from public.shared_events
where id = '10000000-0000-0000-0000-000000000001';

select is(
  count(*)::int,
  0,
  'accepted participant still cannot directly select invite rows'
)
from public.shared_event_invites;

update public.participants
set role = 'host'
where shared_event_id = '10000000-0000-0000-0000-000000000001';

select is(
  role,
  'invitee',
  'participant cannot mutate role through direct table update'
)
from public.participants
where shared_event_id = '10000000-0000-0000-0000-000000000001'
  and user_id = '00000000-0000-0000-0000-000000000002';

select ok(
  p.eta_arrival_time is null,
  'status-only participant cannot expose ETA through status RPC'
)
from public.update_participant_status(
  '10000000-0000-0000-0000-000000000001',
  'behind',
  now() + interval '30 minutes'
) as p;

select is(
  p.sharing_tier,
  'eta',
  'participant can opt into ETA sharing through RPC'
)
from public.update_participant_sharing(
  '10000000-0000-0000-0000-000000000001',
  'eta'
) as p;

select ok(
  p.eta_arrival_time is not null,
  'ETA is stored only after participant opts into ETA sharing'
)
from public.update_participant_status(
  '10000000-0000-0000-0000-000000000001',
  'on_track',
  now() + interval '25 minutes'
) as p;

select tests.authenticate_as('00000000-0000-0000-0000-000000000003', true);

select ok(
  tests.throws_security_error($sql$
    select *
    from public.accept_group_invite(
      'host-generated-token-00000000000000000001',
      'Jordan',
      'status'
    )
  $sql$),
  'second invitee cannot accept the POC one-invitee event'
);

select tests.authenticate_as('00000000-0000-0000-0000-000000000001', false);

select is(
  count(*)::int,
  2,
  'host can read both host and invitee participant rows'
)
from public.participants
where shared_event_id = '10000000-0000-0000-0000-000000000001';

select tests.authenticate_as('00000000-0000-0000-0000-000000000002', true);

select is(
  p.status,
  'arrived',
  'participant can mark themselves arrived through RPC'
)
from public.mark_participant_arrived(
  '10000000-0000-0000-0000-000000000001'
) as p;

select * from finish();

rollback;
