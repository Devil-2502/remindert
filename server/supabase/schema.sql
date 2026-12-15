-- ReminderT 5.0: lược đồ máy chủ cho đồng bộ và danh sách chia sẻ.
-- Chạy một lần trong Supabase: Dashboard > SQL Editor > dán toàn bộ > Run.
-- Chạy lại nhiều lần cũng an toàn (if not exists / or replace).

-- ---------- Hồ sơ hiển thị (tên hiện trong danh sách chia sẻ) ----------
create table if not exists public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  display_name text not null default ''
);
alter table public.profiles enable row level security;
drop policy if exists "profiles_self" on public.profiles;
create policy "profiles_self" on public.profiles
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- Danh sách chia sẻ ----------
create table if not exists public.shared_lists (
  list_uid text primary key,
  owner uuid not null references auth.users on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.list_members (
  list_uid text not null references public.shared_lists on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  role text not null check (role in ('owner', 'editor', 'viewer')),
  display_name text not null default '',
  primary key (list_uid, user_id)
);
create table if not exists public.invites (
  token text primary key,
  list_uid text not null references public.shared_lists on delete cascade,
  role text not null check (role in ('editor', 'viewer')),
  created_by uuid not null references auth.users on delete cascade,
  expires_at timestamptz not null default now() + interval '7 days'
);
alter table public.shared_lists enable row level security;
alter table public.list_members enable row level security;
alter table public.invites enable row level security;
-- Không có policy cho invites: chỉ đọc/ghi qua các hàm security definer bên dưới.

create or replace function public.my_role(l text) returns text
language sql stable security definer set search_path = public as $$
  select role from list_members where list_uid = l and user_id = auth.uid()
$$;

drop policy if exists "shared_lists_member" on public.shared_lists;
create policy "shared_lists_member" on public.shared_lists
  for select using (public.my_role(list_uid) is not null);
drop policy if exists "list_members_member" on public.list_members;
create policy "list_members_member" on public.list_members
  for select using (public.my_role(list_uid) is not null);

-- ---------- Bản ghi đồng bộ ----------
create sequence if not exists public.records_seq;
create table if not exists public.records (
  tbl text not null,
  uid text not null,
  user_id uuid not null references auth.users on delete cascade,
  data jsonb,
  changed_at bigint not null,
  deleted boolean not null default false,
  scope text references public.shared_lists on delete set null,
  edited_by uuid,
  edited_name text,
  seq bigint not null default nextval('public.records_seq'),
  updated_at timestamptz not null default now(),
  primary key (tbl, uid)
);
create index if not exists records_user_seq on public.records (user_id, seq);
create index if not exists records_scope_seq on public.records (scope, seq);
alter table public.records enable row level security;
drop policy if exists "records_read" on public.records;
create policy "records_read" on public.records
  for select using (user_id = auth.uid() or (scope is not null and public.my_role(scope) is not null));
-- Không có policy ghi: mọi thay đổi đi qua push_records để kiểm tra quyền.

-- Gửi thay đổi. Trả về danh sách uid bị từ chối vì thiếu quyền.
create or replace function public.push_records(rows jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r jsonb;
  me uuid := auth.uid();
  old records%rowtype;
  had_old boolean;
  sc text;
  owner_id uuid;
  role text;
  myname text;
  rejected jsonb := '[]'::jsonb;
begin
  if me is null then raise exception 'not signed in'; end if;
  select display_name into myname from profiles where user_id = me;
  for r in select * from jsonb_array_elements(rows) loop
    select * into old from records where tbl = r->>'tbl' and uid = r->>'uid';
    had_old := found;
    sc := coalesce(r->>'scope', case when had_old and old.user_id <> me then old.scope end);
    owner_id := me;
    if sc is not null then
      role := my_role(sc);
      if role is null or role = 'viewer' then
        rejected := rejected || to_jsonb(r->>'uid');
        continue;
      end if;
      select owner into owner_id from shared_lists where list_uid = sc;
    elsif had_old and old.user_id <> me then
      -- Bản ghi của người khác mà không qua danh sách chia sẻ: không cho sửa.
      rejected := rejected || to_jsonb(r->>'uid');
      continue;
    end if;
    insert into records (tbl, uid, user_id, data, changed_at, deleted, scope, edited_by, edited_name, seq, updated_at)
    values (r->>'tbl', r->>'uid', owner_id, r->'data', (r->>'changed_at')::bigint,
            coalesce((r->>'deleted')::boolean, false), sc, me, coalesce(myname, ''), nextval('records_seq'), now())
    on conflict (tbl, uid) do update set
      user_id = excluded.user_id, data = excluded.data, changed_at = excluded.changed_at,
      deleted = excluded.deleted, scope = excluded.scope, edited_by = excluded.edited_by,
      edited_name = excluded.edited_name, seq = excluded.seq, updated_at = now();
  end loop;
  return rejected;
end $$;

-- Chủ chia sẻ một danh sách: gắn danh sách, việc và việc con của nó vào phạm vi chia sẻ.
create or replace function public.share_list(l text, my_name text) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  insert into profiles (user_id, display_name) values (me, my_name)
    on conflict (user_id) do update set display_name = excluded.display_name;
  insert into shared_lists (list_uid, owner) values (l, me) on conflict do nothing;
  if (select owner from shared_lists where list_uid = l) is distinct from me then raise exception 'not owner'; end if;
  insert into list_members (list_uid, user_id, role, display_name) values (l, me, 'owner', my_name)
    on conflict (list_uid, user_id) do update set display_name = excluded.display_name;
  update records set scope = l, seq = nextval('records_seq')
    where user_id = me and (
      (tbl = 'lists' and uid = l) or
      (tbl = 'tasks' and data->>'list_id' = l) or
      (tbl = 'subtasks' and data->>'task_id' in (select uid from records where tbl = 'tasks' and data->>'list_id' = l and user_id = me)));
end $$;

create or replace function public.create_invite(l text, r text) returns text
language plpgsql security definer set search_path = public as $$
declare t text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if my_role(l) is distinct from 'owner' then raise exception 'only owner can invite'; end if;
  if r not in ('editor', 'viewer') then raise exception 'bad role'; end if;
  insert into invites (token, list_uid, role, created_by) values (t, l, r, auth.uid());
  return t;
end $$;

-- Người nhận dùng mã mời. Trả về {list_uid, role}.
create or replace function public.join_list(t text, my_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare inv invites%rowtype;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into inv from invites where token = t and expires_at > now();
  if not found then raise exception 'invite invalid or expired'; end if;
  insert into profiles (user_id, display_name) values (auth.uid(), my_name)
    on conflict (user_id) do update set display_name = excluded.display_name;
  insert into list_members (list_uid, user_id, role, display_name) values (inv.list_uid, auth.uid(), inv.role, my_name)
    on conflict (list_uid, user_id) do nothing;
  return jsonb_build_object('list_uid', inv.list_uid, 'role', my_role(inv.list_uid));
end $$;

-- Danh sách tôi đang tham gia: [{list_uid, role, owner_name}].
create or replace function public.my_shares() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('list_uid', m.list_uid, 'role', m.role,
    'owner_name', (select o.display_name from list_members o where o.list_uid = m.list_uid and o.role = 'owner'))), '[]'::jsonb)
  from list_members m where m.user_id = auth.uid()
$$;

create or replace function public.set_member_role(l text, member uuid, r text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if my_role(l) is distinct from 'owner' or member = auth.uid() then raise exception 'not allowed'; end if;
  if r = 'remove' then delete from list_members where list_uid = l and user_id = member;
  else update list_members set role = r where list_uid = l and user_id = member and r in ('editor', 'viewer');
  end if;
end $$;

-- Rời danh sách. Dữ liệu của người khác trên máy chủ giữ nguyên. Chủ rời thì
-- ngừng chia sẻ: mọi thành viên khác mất quyền, bản ghi trở lại là của chủ.
create or replace function public.leave_list(l text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if my_role(l) = 'owner' then
    update records set scope = null, seq = nextval('records_seq') where scope = l;
    delete from shared_lists where list_uid = l;
  else
    delete from list_members where list_uid = l and user_id = auth.uid();
  end if;
end $$;

-- Xóa toàn bộ dữ liệu của tôi trên máy chủ (dữ liệu trên điện thoại không bị đụng tới).
create or replace function public.delete_my_cloud_data() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from shared_lists where owner = auth.uid();
  delete from list_members where user_id = auth.uid();
  delete from records where user_id = auth.uid();
  delete from profiles where user_id = auth.uid();
end $$;

grant execute on function public.push_records(jsonb), public.share_list(text, text), public.create_invite(text, text),
  public.join_list(text, text), public.my_shares(), public.set_member_role(text, uuid, text), public.leave_list(text),
  public.delete_my_cloud_data() to authenticated;
revoke execute on function public.push_records(jsonb), public.share_list(text, text), public.create_invite(text, text),
  public.join_list(text, text), public.my_shares(), public.set_member_role(text, uuid, text), public.leave_list(text),
  public.delete_my_cloud_data() from anon;
