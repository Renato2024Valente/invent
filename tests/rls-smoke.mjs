import {PGlite} from '@electric-sql/pglite';
import fs from 'node:fs';
const db=new PGlite();
await db.exec(`
create role anon; create role authenticated;
create schema auth; create schema storage;
create table auth.users(id uuid primary key,raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid default gen_random_uuid() primary key,bucket_id text,name text);
create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name,'/') $$;
alter table storage.objects enable row level security;
grant usage on schema auth,storage,public to anon,authenticated;
grant select,insert,delete on storage.objects to authenticated;
`);
await db.exec(fs.readFileSync(new URL('../supabase/migrations/001_core.sql',import.meta.url),'utf8'));
const a='10000000-0000-4000-8000-000000000001',b='10000000-0000-4000-8000-000000000002',c='10000000-0000-4000-8000-000000000003',adm='10000000-0000-4000-8000-000000000004';
for(const [id,role] of [[a,'inventor'],[b,'company'],[c,'company'],[adm,'admin']]) await db.query('insert into auth.users values ($1,$2)',[id,JSON.stringify({name:role,role})]);
const roleCheck=await db.query('select role from profiles where id=$1',[adm]); if(roleCheck.rows[0].role!=='inventor')throw Error('admin escalation');await db.query("update profiles set role='admin' where id=$1",[adm]);
async function login(id){await db.exec('reset role');await db.query("select set_config('request.jwt.claim.sub',$1,false)",[id]);await db.exec('set role authenticated')}
async function deny(label,sql,par=[]){try{await db.query(sql,par);throw Error('UNEXPECTED SUCCESS '+label)}catch(e){if(e.message.startsWith('UNEXPECTED'))throw e;console.log('PASS deny',label)}}
async function eq(label,sql,val,par=[]){let r=await db.query(sql,par);let actual=Object.values(r.rows[0]||{})[0];if(String(actual)!==String(val))throw Error(label+': '+actual+' != '+val);console.log('PASS',label)}
await login(a);
await deny('profile privilege escalation',"update profiles set role='admin' where id=$1",[a]);
const p=(await db.query("insert into projects(title,summary,category,patent_status,patent_number,modality) values('Sample robot','Nonconfidential sample','Robótica','filed','TEST','license') returning id")).rows[0].id;
await deny('owner direct publication',"update projects set status='published' where id=$1",[p]);
await db.query("update projects set status='submitted' where id=$1",[p]);
await login(b);await eq('company cannot see submitted draft','select count(*) from projects',0);
await login(adm);await db.query("update projects set status='published',verified=true where id=$1",[p]);
await login(b);await eq('catalog visible after review','select count(*) from projects',1);
const deal=(await db.query("insert into proposals(project_id,owner_id,amount,currency,modality,note) values($1,$2,100,'BRL','license','Example') returning id",[p,a])).rows[0].id;
await deny('buyer cannot accept own proposal',"select respond_proposal($1,'accepted')",[deal]);
await db.query("insert into messages(proposal_id,body) values($1,'Hello')",[deal]);
const req=(await db.query("insert into access_requests(project_id,owner_id,nda_version) values($1,$2,'v1') returning id",[p,a])).rows[0].id;
const path=a+'/'+p+'/sample';
await login(a);await db.query("insert into storage.objects(bucket_id,name) values('vault',$1)",[path]);
await db.query("insert into documents(project_id,path,filename,sha256) values($1,$2,'sample.pdf',$3)",[p,path,'a'.repeat(64)]);
await db.query("select respond_proposal($1,'accepted')",[deal]);
await login(c);await eq('unrelated company proposals hidden','select count(*) from proposals',0);await eq('unrelated company messages hidden','select count(*) from messages',0);
await login(b);await eq('requested but not approved files hidden','select count(*) from storage.objects',0);
await login(a);await db.query("select respond_access($1,'approved')",[req]);
await login(b);await eq('approved document visible','select count(*) from documents',1);await eq('approved storage object visible','select count(*) from storage.objects',1);
await login(c);await eq('other company storage hidden','select count(*) from storage.objects',0);
await login(a);await db.query("select respond_access($1,'revoked')",[req]);
await login(b);await eq('revoked document hidden','select count(*) from documents',0);await eq('revoked object hidden','select count(*) from storage.objects',0);
console.log('MIGRATION AND RLS SMOKE TESTS PASSED (local emulation, not live Supabase)');
await db.close();
