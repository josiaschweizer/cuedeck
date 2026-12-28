-- Online presentations: one row per deck and per slide, so two people can edit different slides at the same time.
-- Clients write through save_deck() and are told about changes on the Realtime topic "deck:<id>".

create schema if not exists private;
grant usage on schema private to anon, authenticated;

create table public.decks (
    id uuid primary key default gen_random_uuid(),
    owner_id uuid not null default auth.uid() references auth.users on delete cascade,
    name text not null check (char_length(name) between 1 and 200),
    -- project.json without slides and timer results. Results stay on each device, because several people rehearse.
    project jsonb not null default '{}',
    revision bigint not null default 1,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);
create index decks_owner on public.decks (owner_id);

create table public.deck_slides (
    deck_id uuid not null references public.decks on delete cascade,
    id text not null,
    position integer not null,
    -- The slide as in project.json.
    data jsonb not null,
    -- SHA-256 of the SVG, stored in the bucket "slides" as <deck_id>/<svg_hash>.svg.
    svg_hash text not null check (svg_hash ~ '^[0-9a-f]{64}$'),
    primary key (deck_id, id)
);

create table public.deck_members (
    deck_id uuid not null references public.decks on delete cascade,
    user_id uuid not null references auth.users on delete cascade,
    role text not null check (role in ('view', 'edit')),
    email text not null default '',
    primary key (deck_id, user_id)
);
create index deck_members_user on public.deck_members (user_id);

create table public.deck_links (
    -- 122 random bits: whoever knows the token has the link's access.
    token text primary key default replace(gen_random_uuid()::text, '-', ''),
    deck_id uuid not null references public.decks on delete cascade,
    role text not null check (role in ('view', 'edit')),
    unique (deck_id, role)
);

-- Access -------------------------------------------------------------------------------------------------------------

-- 'owner', 'edit', 'view' or null. People without an account send the link's token as the header x-share-token and may
-- only view, also with an edit link. Security definer, because the policies of the tables read here use this function.
create function private.deck_role(deck uuid) returns text
language sql stable security definer set search_path = ''
as $$
    select coalesce(
        (select 'owner' from public.decks where id = deck and owner_id = auth.uid()),
        (select role from public.deck_members where deck_id = deck and user_id = auth.uid()),
        (select 'view' from public.deck_links
         where deck_id = deck
             and token = nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-share-token'
         limit 1)
    )
$$;

create function private.can_edit(deck uuid) returns boolean
language sql stable set search_path = ''
as $$ select coalesce(private.deck_role(deck) in ('owner', 'edit'), false) $$;

-- The deck of a file in the bucket "slides", null for any other path.
create function private.deck_of_file(path text) returns uuid
language sql immutable set search_path = ''
as $$
    select case when path ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f]{64}\.svg$'
        then split_part(path, '/', 1)::uuid end
$$;

revoke execute on all functions in schema private from public;
grant execute on all functions in schema private to anon, authenticated;

alter table public.decks enable row level security;
alter table public.deck_slides enable row level security;
alter table public.deck_members enable row level security;
alter table public.deck_links enable row level security;

revoke all on public.decks, public.deck_slides, public.deck_members, public.deck_links from anon, authenticated;
grant select on public.decks, public.deck_slides to anon, authenticated;
-- By column, so nobody can hand a deck to someone else or change its revision.
grant insert (id, name, project), update (name, project), delete on public.decks to authenticated;
grant insert, update, delete on public.deck_slides to authenticated;
grant select, delete on public.deck_members to authenticated;
grant select, insert (deck_id, role), delete on public.deck_links to authenticated;

-- The owner is compared directly, because deck_role() does not see a row inserted by the same statement.
create policy "read" on public.decks for select to anon, authenticated
    using (owner_id = (select auth.uid()) or private.deck_role(id) is not null);
create policy "create" on public.decks for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "edit" on public.decks for update to authenticated using (private.can_edit(id));
create policy "delete" on public.decks for delete to authenticated using (owner_id = (select auth.uid()));

create policy "read" on public.deck_slides for select to anon, authenticated
    using (private.deck_role(deck_id) is not null);
create policy "add" on public.deck_slides for insert to authenticated with check (private.can_edit(deck_id));
create policy "edit" on public.deck_slides for update to authenticated using (private.can_edit(deck_id));
create policy "delete" on public.deck_slides for delete to authenticated using (private.can_edit(deck_id));

create policy "read" on public.deck_members for select to authenticated
    using (user_id = (select auth.uid()) or private.deck_role(deck_id) = 'owner');
create policy "remove or leave" on public.deck_members for delete to authenticated
    using (user_id = (select auth.uid()) or private.deck_role(deck_id) = 'owner');

create policy "read" on public.deck_links for select to authenticated using (private.deck_role(deck_id) = 'owner');
create policy "create" on public.deck_links for insert to authenticated
    with check (private.deck_role(deck_id) = 'owner');
create policy "delete" on public.deck_links for delete to authenticated
    using (private.deck_role(deck_id) = 'owner');

-- Slide pictures. Files are named by content and never change, so there is no update policy.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('slides', 'slides', false, 20971520, array['image/svg+xml']);

create policy "read slides" on storage.objects for select to anon, authenticated
    using (bucket_id = 'slides' and private.deck_role(private.deck_of_file(name)) is not null);
create policy "add slides" on storage.objects for insert to authenticated
    with check (bucket_id = 'slides' and private.can_edit(private.deck_of_file(name)));
create policy "delete slides" on storage.objects for delete to authenticated
    using (bucket_id = 'slides' and private.deck_role(private.deck_of_file(name)) = 'owner');

-- Changes ------------------------------------------------------------------------------------------------------------

create function private.touch_deck() returns trigger
language plpgsql set search_path = ''
as $$
begin
    new.revision := old.revision + 1;
    new.updated_at := now();
    return new;
end
$$;
create trigger touch before update on public.decks for each row execute function private.touch_deck();

-- The message says only that something changed; readers then load the deck with their own rights. The topic can
-- therefore be public, which also lets people without an account listen.
create function private.announce_deck() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
    perform realtime.send(
        jsonb_build_object('revision', case when tg_op = 'UPDATE' then new.revision end),
        'changed', 'deck:' || old.id, false);
    return null;
end
$$;
create trigger announce after update or delete on public.decks
    for each row execute function private.announce_deck();

-- Saves changed parts in one transaction and returns the new revision. Only the given top-level fields of the project
-- and the given slides are replaced, so what other people changed meanwhile stays.
create function public.save_deck(
    deck uuid, new_name text default null, new_project jsonb default '{}', changed_slides jsonb default '[]',
    removed_slides text[] default '{}'
) returns bigint
language plpgsql set search_path = ''
as $$
declare
    new_revision bigint;
begin
    -- First, because it locks the deck: parallel saves run one after the other.
    update public.decks set name = coalesce(new_name, name), project = project || new_project
        where id = deck returning revision into new_revision;
    if new_revision is null then
        raise exception 'No permission to edit this deck' using errcode = '42501';
    end if;
    delete from public.deck_slides where deck_id = deck and id = any (removed_slides);
    insert into public.deck_slides (deck_id, id, position, data, svg_hash)
        select deck, slide ->> 'id', (slide ->> 'position')::integer, slide -> 'data', slide ->> 'svg_hash'
        from jsonb_array_elements(changed_slides) as slide
        on conflict (deck_id, id) do update
            set position = excluded.position, data = excluded.data, svg_hash = excluded.svg_hash;
    return new_revision;
end
$$;

-- Sharing ------------------------------------------------------------------------------------------------------------

-- The deck behind a link and what the link allows; no row for an unknown token.
create function public.find_link(link_token text) returns table (deck_id uuid, role text)
language sql stable security definer set search_path = ''
as $$ select l.deck_id, l.role from public.deck_links l where l.token = link_token $$;

-- Adds the signed-in user to the link's deck and returns the deck. A view link never takes away edit rights.
create function public.join_deck(link_token text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
    link public.deck_links;
begin
    if auth.uid() is null then
        raise exception 'Not signed in' using errcode = '42501';
    end if;
    select * into link from public.deck_links where token = link_token;
    if link.deck_id is null
        or exists (select from public.decks where id = link.deck_id and owner_id = auth.uid()) then
        return link.deck_id;
    end if;
    insert into public.deck_members (deck_id, user_id, role, email)
        values (link.deck_id, auth.uid(), link.role, coalesce(auth.jwt() ->> 'email', ''))
        on conflict (deck_id, user_id) do update
            set role = case when public.deck_members.role = 'edit' then 'edit' else excluded.role end;
    return link.deck_id;
end
$$;

revoke execute on function public.save_deck, public.find_link, public.join_deck from public, anon, authenticated;
grant execute on function public.save_deck, public.join_deck to authenticated;
grant execute on function public.find_link to anon, authenticated;
