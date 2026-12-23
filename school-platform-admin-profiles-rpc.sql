-- =====================================================================
-- Admin security-definer RPCs for profiles management
-- Apply AFTER school-platform-rls-hardening-fix.sql
-- =====================================================================

-- 0. Ensure Supabase authenticated role can execute RLS helper functions
grant execute on function my_school() to authenticated;
grant execute on function my_role() to authenticated;
grant execute on function is_admin() to authenticated;
grant execute on function my_children() to authenticated;
grant execute on function my_class_ids() to authenticated;
grant execute on function my_students() to authenticated;
grant execute on function my_guardian_ids() to authenticated;
grant execute on function guardian_in_my_school(uuid) to authenticated;

-- 1. Change a user's role within the admin's own school
create or replace function admin_set_profile_role(
  p_target_user_id uuid,
  p_new_role user_role
) returns profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_school uuid;
  v_target profiles%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not is_admin() then
    raise exception 'Only admin can change user roles';
  end if;

  v_actor_school := my_school();
  if v_actor_school is null then
    raise exception 'Admin profile is missing or inactive';
  end if;

  select * into v_target
  from profiles
  where id = p_target_user_id
    and school_id = v_actor_school
  for update;

  if not found then
    raise exception 'Target profile not found in your school';
  end if;

  if p_target_user_id = auth.uid() and p_new_role <> 'admin' then
    raise exception 'Cannot remove your own admin role';
  end if;

  update profiles
  set role = p_new_role
  where id = p_target_user_id
  returning * into v_target;

  return v_target;
end $$;

-- 2. Activate or deactivate a user
create or replace function admin_set_profile_active(
  p_target_user_id uuid,
  p_active boolean
) returns profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_school uuid;
  v_target profiles%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not is_admin() then
    raise exception 'Only admin can change user active status';
  end if;

  v_actor_school := my_school();
  if v_actor_school is null then
    raise exception 'Admin profile is missing or inactive';
  end if;

  if p_target_user_id = auth.uid() and not p_active then
    raise exception 'Cannot deactivate your own admin account';
  end if;

  update profiles
  set active = p_active
  where id = p_target_user_id
    and school_id = v_actor_school
  returning * into v_target;

  if not found then
    raise exception 'Target profile not found in your school';
  end if;

  return v_target;
end $$;

-- 3. Update a user's contact details
create or replace function admin_update_profile_contact(
  p_target_user_id uuid,
  p_full_name text,
  p_phone text,
  p_email text
) returns profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_school uuid;
  v_clean_name text;
  v_clean_phone text;
  v_clean_email text;
  v_target profiles%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not is_admin() then
    raise exception 'Only admin can update user contact details';
  end if;

  v_actor_school := my_school();
  if v_actor_school is null then
    raise exception 'Admin profile is missing or inactive';
  end if;

  v_clean_name := nullif(trim(coalesce(p_full_name, '')), '');
  if v_clean_name is null then
    raise exception 'Full name is required';
  end if;

  v_clean_phone := nullif(trim(coalesce(p_phone, '')), '');
  v_clean_email := nullif(lower(trim(coalesce(p_email, ''))), '');

  update profiles
  set full_name = v_clean_name,
      phone = v_clean_phone,
      email = v_clean_email
  where id = p_target_user_id
    and school_id = v_actor_school
  returning * into v_target;

  if not found then
    raise exception 'Target profile not found in your school';
  end if;

  return v_target;
end $$;

-- 4. Lock down function execution to authenticated only
revoke execute on function admin_set_profile_role(uuid, user_role) from public, anon;
revoke execute on function admin_set_profile_active(uuid, boolean) from public, anon;
revoke execute on function admin_update_profile_contact(uuid, text, text, text) from public, anon;

grant execute on function admin_set_profile_role(uuid, user_role) to authenticated;
grant execute on function admin_set_profile_active(uuid, boolean) to authenticated;
grant execute on function admin_update_profile_contact(uuid, text, text, text) to authenticated;
