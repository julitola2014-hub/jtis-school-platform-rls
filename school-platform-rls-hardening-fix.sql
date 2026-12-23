-- Follow-up to school-platform-rls-hardening.sql. Apply AFTER it.
-- Fix: do the same-school guardian check in a security definer helper to avoid infinite RLS recursion.

create or replace function guardian_in_my_school(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from guardians where id = g and school_id = my_school())
$$;
revoke execute on function guardian_in_my_school(uuid) from public, anon;
revoke execute on function my_guardian_ids() from public, anon;

drop policy if exists sg_admin_write on student_guardians;
create policy sg_admin_write on student_guardians for all
  using (is_admin()
         and student_id in (select id from students where school_id = my_school())
         and guardian_in_my_school(guardian_id))
  with check (is_admin()
         and student_id in (select id from students where school_id = my_school())
         and guardian_in_my_school(guardian_id));
