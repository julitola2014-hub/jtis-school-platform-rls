-- =====================================================================
-- Hardening patch for school-platform-rls-staff.sql
-- Apply AFTER school-platform-rls-staff.sql
-- =====================================================================

-- 1. Lock down profiles self-update to full_name only (protect phone/email/role/active)
revoke update on profiles from authenticated;
grant update (full_name) on profiles to authenticated;

-- 2. Restrict complaint reassignment to active staff in the same school
create or replace function guard_complaint_update()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.assignee_id is distinct from old.assignee_id then
    if my_role() not in ('admin', 'head_of_school') then
      raise exception 'Only admin or head_of_school can reassign a complaint';
    end if;

    if new.assignee_id is not null and not exists (
      select 1 from profiles p
      where p.id = new.assignee_id
        and p.school_id = new.school_id
        and p.active
        and p.role <> 'parent'
    ) then
      raise exception 'Assignee must be an active staff member in the same school';
    end if;
  end if;

  return new;
end $$;

drop trigger if exists complaint_update_guard on complaints;
create trigger complaint_update_guard
  before update on complaints
  for each row execute function guard_complaint_update();

-- 3. Resolve school_id from the row first (handles service-role/null auth.uid())
create or replace function audit_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_record_id text;
begin
  v_school := coalesce(
    (to_jsonb(new) ->> 'school_id')::uuid,
    (to_jsonb(old) ->> 'school_id')::uuid,
    my_school()
  );
  v_record_id := coalesce(to_jsonb(new) ->> 'id', to_jsonb(old) ->> 'id');

  insert into audit_log (school_id, user_id, action, table_name, record_id)
  values (v_school, auth.uid(), lower(tg_op), tg_table_name, v_record_id);

  return coalesce(new, old);
end $$;

-- 4. Close cross-school FK checks on admin join-table writes
drop policy if exists sg_admin_write on student_guardians;
create policy sg_admin_write on student_guardians for all
  using (
    is_admin()
    and student_id in (select id from students where school_id = my_school())
    and guardian_id in (select id from guardians where school_id = my_school())
  )
  with check (
    is_admin()
    and student_id in (select id from students where school_id = my_school())
    and guardian_id in (select id from guardians where school_id = my_school())
  );

drop policy if exists enrolments_admin_write on enrolments;
create policy enrolments_admin_write on enrolments for all
  using (
    is_admin()
    and student_id in (select id from students where school_id = my_school())
    and class_id in (select id from classes where school_id = my_school())
    and session_id in (select id from academic_sessions where school_id = my_school())
  )
  with check (
    is_admin()
    and student_id in (select id from students where school_id = my_school())
    and class_id in (select id from classes where school_id = my_school())
    and session_id in (select id from academic_sessions where school_id = my_school())
  );

drop policy if exists teacher_classes_admin on teacher_classes;
create policy teacher_classes_admin on teacher_classes for all
  using (
    is_admin()
    and class_id in (select id from classes where school_id = my_school())
    and teacher_id in (select id from profiles where school_id = my_school() and role in ('teacher', 'class_teacher'))
  )
  with check (
    is_admin()
    and class_id in (select id from classes where school_id = my_school())
    and teacher_id in (select id from profiles where school_id = my_school() and role in ('teacher', 'class_teacher'))
  );

-- 5. Defense-in-depth: remove public/anon execute on helper functions
revoke execute on function my_school() from public, anon;
revoke execute on function my_role() from public, anon;
revoke execute on function is_admin() from public, anon;
revoke execute on function my_children() from public, anon;
revoke execute on function my_class_ids() from public, anon;
revoke execute on function my_students() from public, anon;
revoke execute on function my_guardian_ids() from public, anon;
