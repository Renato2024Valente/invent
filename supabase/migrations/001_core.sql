begin;
create type public.user_role as enum ('inventor','company','investor','admin');
create type public.project_status as enum ('draft','submitted','published','rejected');
create type public.patent_status as enum ('unfiled','filed','granted');
create type public.deal_status as enum ('pending','accepted','declined','withdrawn');
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 name text not null check(length(name) between 1 and 100),
 role public.user_role not null default 'inventor',
 created_at timestamptz default now()
);
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,name,role) values(new.id,left(coalesce(nullif(new.raw_user_meta_data->>'name',''),'Novo usuário'),100),
 case new.raw_user_meta_data->>'role' when 'company' then 'company'::public.user_role when 'investor' then 'investor'::public.user_role else 'inventor'::public.user_role end);
 return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
create function public.is_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role='admin')
$$;
create function public.has_role(r public.user_role) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role=r)
$$;
create table public.projects (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null default auth.uid() references public.profiles(id),
 title text not null check(length(title) between 3 and 120), summary text not null check(length(summary) between 10 and 2000),
 category text not null, patent_status public.patent_status not null default 'unfiled', patent_number text,
 status public.project_status not null default 'draft', verified boolean not null default false,
 price numeric(14,2) check(price>=0), currency text not null default 'BRL' check(currency in ('BRL','USD','EUR')),
 modality text not null check(modality in ('sale','license','investment','partnership')),
 created_at timestamptz not null default now(),
 check(status not in ('submitted','published') or (patent_status <> 'unfiled' and nullif(btrim(patent_number),'') is not null))
);
create table public.proposals (
 id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id),
 buyer_id uuid not null default auth.uid() references public.profiles(id), owner_id uuid not null references public.profiles(id),
 amount numeric(14,2) not null check(amount>0), currency text not null check(currency in ('BRL','USD','EUR')),
 modality text not null check(modality in ('sale','license','investment','partnership')),
 note text not null check(length(note)<=2000), status public.deal_status not null default 'pending',
 created_at timestamptz not null default now(), check(buyer_id<>owner_id)
);
create table public.messages (
 id uuid primary key default gen_random_uuid(), proposal_id uuid not null references public.proposals(id),
 sender_id uuid not null default auth.uid() references public.profiles(id), body text not null check(length(body) between 1 and 4000),
 created_at timestamptz not null default now()
);
create table public.access_requests (
 id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id),
 requester_id uuid not null default auth.uid() references public.profiles(id), owner_id uuid not null references public.profiles(id),
 nda_version text not null check(nda_version='v1'), accepted_at timestamptz not null default now(),
 status text not null default 'pending' check(status in ('pending','approved','revoked','declined')),
 unique(project_id,requester_id), check(requester_id<>owner_id)
);
create table public.documents (
 id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id),
 owner_id uuid not null default auth.uid() references public.profiles(id), path text unique not null,
 filename text not null, sha256 text not null check(sha256 ~ '^[a-f0-9]{64}$'), created_at timestamptz default now()
);
create index projects_owner_idx on public.projects(owner_id);
create index proposals_parties_idx on public.proposals(owner_id,buyer_id);
create index messages_proposal_idx on public.messages(proposal_id,created_at);
create index access_project_idx on public.access_requests(project_id,requester_id,status);
alter table public.profiles enable row level security;
alter table public.projects enable row level security;
alter table public.proposals enable row level security;
alter table public.messages enable row level security;
alter table public.access_requests enable row level security;
alter table public.documents enable row level security;
create policy profile_read on public.profiles for select to authenticated using(id=auth.uid() or public.is_admin());
create policy project_read on public.projects for select to anon,authenticated using(status='published' or owner_id=auth.uid() or (public.is_admin() and status in ('submitted','published','rejected')));
create policy project_insert on public.projects for insert to authenticated with check(owner_id=auth.uid() and public.has_role('inventor') and status='draft' and not verified);
create policy project_edit on public.projects for update to authenticated using(owner_id=auth.uid() and status in ('draft','rejected')) with check(owner_id=auth.uid() and status in ('draft','submitted') and not verified);
create policy project_admin on public.projects for update to authenticated using(public.is_admin()) with check(public.is_admin());
create policy proposal_read on public.proposals for select to authenticated using(buyer_id=auth.uid() or owner_id=auth.uid());
create policy proposal_insert on public.proposals for insert to authenticated with check(buyer_id=auth.uid() and (public.has_role('company') or public.has_role('investor')) and status='pending' and exists(select 1 from public.projects p where p.id=project_id and p.owner_id=proposals.owner_id and p.status='published' and p.currency=proposals.currency));
create policy message_read on public.messages for select to authenticated using(exists(select 1 from public.proposals p where p.id=proposal_id and (p.buyer_id=auth.uid() or p.owner_id=auth.uid())));
create policy message_insert on public.messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.proposals p where p.id=proposal_id and (p.buyer_id=auth.uid() or p.owner_id=auth.uid())));
create policy request_read on public.access_requests for select to authenticated using(requester_id=auth.uid() or owner_id=auth.uid());
create policy request_insert on public.access_requests for insert to authenticated with check(requester_id=auth.uid() and (public.has_role('company') or public.has_role('investor')) and status='pending' and exists(select 1 from public.projects p where p.id=project_id and p.owner_id=access_requests.owner_id and p.status='published'));
create function public.can_read_document(pid uuid, owner uuid) returns boolean language sql stable security definer set search_path='' as $$
 select owner=auth.uid() or exists(select 1 from public.access_requests a where a.project_id=pid and a.owner_id=owner and a.requester_id=auth.uid() and a.status='approved')
$$;
create policy document_read on public.documents for select to authenticated using(public.can_read_document(project_id,owner_id));
create policy document_insert on public.documents for insert to authenticated with check(owner_id=auth.uid() and split_part(path,'/',1)=auth.uid()::text and split_part(path,'/',2)=project_id::text and exists(select 1 from public.projects p where p.id=project_id and p.owner_id=auth.uid()));
-- Restricted columns prevent self-promotion, false verification, changing parties, or tampering with acceptance timestamps.
revoke all on public.profiles,public.projects,public.proposals,public.messages,public.access_requests,public.documents from anon,authenticated;
grant select on public.projects to anon,authenticated;
grant select on public.profiles,public.proposals,public.messages,public.access_requests,public.documents to authenticated;
grant insert(title,summary,category,patent_status,patent_number,price,currency,modality) on public.projects to authenticated;
grant update(title,summary,category,patent_status,patent_number,price,currency,modality,status,verified) on public.projects to authenticated;
grant insert(project_id,owner_id,amount,currency,modality,note) on public.proposals to authenticated;
grant insert(proposal_id,body) on public.messages to authenticated;
grant insert(project_id,owner_id,nda_version) on public.access_requests to authenticated;
grant insert(project_id,path,filename,sha256) on public.documents to authenticated;
-- State changes via RPC; party identities cannot be rewritten.
create function public.respond_proposal(pid uuid, decision public.deal_status) returns void language plpgsql security definer set search_path='' as $$
begin
 update public.proposals set status=decision where id=pid and status='pending' and ((owner_id=auth.uid() and decision in ('accepted','declined')) or (buyer_id=auth.uid() and decision='withdrawn'));
 if not found then raise exception 'Not authorized or invalid state'; end if;
end $$;
create function public.respond_access(rid uuid, decision text) returns void language plpgsql security definer set search_path='' as $$
begin
 update public.access_requests set status=decision where id=rid and owner_id=auth.uid() and ((status='pending' and decision in ('approved','declined')) or (status='approved' and decision='revoked'));
 if not found then raise exception 'Not authorized or invalid state'; end if;
end $$;
-- Verified requires admin; content may only be edited by owner as a draft. Admin reviews submitted projects.
create function public.guard_project() returns trigger language plpgsql set search_path='' as $$
begin
 if not public.is_admin() then
  if new.verified or old.verified or (old.status not in ('draft','rejected')) or new.status not in ('draft','submitted') then raise exception 'Invalid project change'; end if;
 else
  if new.status='published' and old.status not in ('submitted','published') then raise exception 'Review submitted project first'; end if;
 end if;
 return new;
end $$;
create trigger guard_project before update on public.projects for each row execute function public.guard_project();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('vault','vault',false,20971520,array['application/pdf','application/octet-stream','image/jpeg','image/png','text/plain','model/stl'])
 on conflict(id) do nothing;
create policy vault_upload on storage.objects for insert to authenticated with check(bucket_id='vault' and (storage.foldername(name))[1]=auth.uid()::text and exists(select 1 from public.projects p where p.owner_id=auth.uid() and p.id::text=(storage.foldername(name))[2]));
create policy vault_read on storage.objects for select to authenticated using(bucket_id='vault' and ((storage.foldername(name))[1]=auth.uid()::text or exists(select 1 from public.documents d where d.path=name and public.can_read_document(d.project_id,d.owner_id))));
create policy vault_delete on storage.objects for delete to authenticated using(bucket_id='vault' and (storage.foldername(name))[1]=auth.uid()::text);
revoke execute on function public.handle_new_user() from public,anon,authenticated;
revoke execute on function public.respond_proposal(uuid,public.deal_status),public.respond_access(uuid,text) from public,anon;
grant execute on function public.respond_proposal(uuid,public.deal_status),public.respond_access(uuid,text) to authenticated;
commit;
