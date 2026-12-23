-- School platform: Phase 1 access rules for staff, admin and audit_log.
-- Run AFTER school-platform-schema.sql. Written for PostgreSQL 15+ (needs security_invoker views) and Supabase-style auth.uid().
-- STATUS: tested locally on PostgreSQL 16 against school-platform-seed-test.sql. Needs independent review before real data.

alter table academic_sessions add column if not exists is_current boolean not null default false;
create unique index if not exists one_current_session on academic_sessions (school_id) where is_current;

create table if not exists teacher_classes (
  teacher_id uuid references profiles(id),
  class_id uuid references classes(id),
  primary key (teacher_id, class_id)
);

-- ---------- Helpers (security definer so they can read profiles without recursion) ----------
create or replace function my_school() returns uuid language sql stable security definer set search_path = public as $$
  select school_id from profiles where id = auth.uid() and active
$$;

create or replace function my_role() returns user_role language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid() and active
$$;

create or replace function is_admin() returns boolean language sql stable as $$ select coalesce(my_role() = 'admin', false) $$;

create or replace function my_children() returns setof uuid language sql stable security definer set search_path = public as $$
  select sg.student_id from student_guardians sg
  join guardians g on g.id = sg.guardian_id
  join profiles p on p.id = g.user_id and p.active
  where g.user_id = auth.uid()
$$;

create or replace function my_class_ids() returns setof uuid language sql stable security definer set search_path = public as $$
  select id from classes where class_teacher_id = auth.uid() and my_role() in ('teacher','class_teacher')
  union
  select tc.class_id from teacher_classes tc where tc.teacher_id = auth.uid() and my_role() in ('teacher','class_teacher')
$$;

create or replace function my_students() returns setof uuid language sql stable security definer set search_path = public as $$
  select e.student_id from enrolments e
  join academic_sessions s on s.id = e.session_id and s.is_current
  where e.class_id in (select my_class_ids())
$$;

-- ---------- Turn RLS on everywhere ----------
alter table schools            enable row level security;
alter table profiles           enable row level security;
alter table academic_sessions  enable row level security;
alter table terms              enable row level security;
alter table classes            enable row level security;
alter table subjects           enable row level security;
alter table class_subjects     enable row level security;
alter table teacher_classes    enable row level security;
alter table guardians          enable row level security;
alter table student_guardians  enable row level security;
alter table enrolments         enable row level security;
alter table grade_scales       enable row level security;
alter table grade_bands        enable row level security;
alter table term_remarks       enable row level security;
alter table announcements      enable row level security;
alter table complaint_routes   enable row level security;
alter table audit_log          enable row level security;

alter view result_cumulative set (security_invoker = true);

revoke all on all tables in schema public from anon;

-- ---------- schools, profiles ----------
create policy schools_read on schools for select using (id = my_school());
create policy schools_admin_update on schools for update using (id = my_school() and is_admin()) with check (id = my_school());

create policy profiles_self_read on profiles for select using (id = auth.uid());
create policy profiles_leadership_read on profiles for select
  using (school_id = my_school() and my_role() in ('admin','head_of_school'));
create policy profiles_accounts_read_parents on profiles for select
  using (school_id = my_school() and my_role() = 'accounts' and role = 'parent');
create policy profiles_teacher_read_parents on profiles for select
  using (my_role() in ('teacher','class_teacher') and role = 'parent' and id in (
    select g.user_id from guardians g join student_guardians sg on sg.guardian_id = g.id
    where sg.student_id in (select my_students())));
create policy profiles_self_update on profiles for update
  using (id = auth.uid())
  with check (id = auth.uid() and role = my_role() and school_id = my_school() and active);
create policy profiles_admin_all on profiles for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());

-- ---------- people and enrolment ----------
create policy students_leadership_read on students for select
  using (school_id = my_school() and my_role() in ('admin','head_of_school','accounts'));
create policy students_teacher_read on students for select
  using (my_role() in ('teacher','class_teacher') and id in (select my_students()));
create policy students_admin_write on students for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());

create policy guardians_parent_own on guardians for select using (user_id = auth.uid());
create policy guardians_staff_read on guardians for select
  using (my_role() <> 'parent' and id in (select guardian_id from student_guardians where student_id in (select id from students)));
create policy guardians_admin_write on guardians for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());

create or replace function my_guardian_ids() returns setof uuid language sql stable security definer set search_path = public as $$
  select id from guardians where user_id = auth.uid()
$$;
create policy sg_parent_own on student_guardians for select using (guardian_id in (select my_guardian_ids()));
create policy sg_staff_read on student_guardians for select
  using (my_role() <> 'parent' and student_id in (select id from students));
create policy sg_admin_write on student_guardians for all
  using (is_admin() and student_id in (select id from students))
  with check (is_admin() and student_id in (select id from students));

create policy enrolments_parent_own on enrolments for select using (student_id in (select my_children()));
create policy enrolments_staff_read on enrolments for select
  using (my_role() <> 'parent' and student_id in (select id from students));
create policy enrolments_admin_write on enrolments for all
  using (is_admin() and student_id in (select id from students))
  with check (is_admin() and student_id in (select id from students));

-- ---------- school reference data ----------
create policy sessions_read on academic_sessions for select using (school_id = my_school());
create policy sessions_admin on academic_sessions for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());
create policy terms_read on terms for select using (session_id in (select id from academic_sessions));
create policy terms_admin on terms for all
  using (is_admin() and session_id in (select id from academic_sessions))
  with check (is_admin() and session_id in (select id from academic_sessions));
create policy classes_read on classes for select using (school_id = my_school());
create policy classes_admin on classes for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());
create policy subjects_read on subjects for select using (school_id = my_school());
create policy subjects_admin on subjects for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());
create policy class_subjects_read on class_subjects for select using (class_id in (select id from classes));
create policy class_subjects_admin on class_subjects for all
  using (is_admin() and class_id in (select id from classes)) with check (is_admin() and class_id in (select id from classes));
create policy grade_scales_read on grade_scales for select using (school_id = my_school());
create policy grade_scales_admin on grade_scales for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());
create policy grade_bands_read on grade_bands for select using (scale_id in (select id from grade_scales));
create policy grade_bands_admin on grade_bands for all
  using (is_admin() and scale_id in (select id from grade_scales)) with check (is_admin() and scale_id in (select id from grade_scales));
create policy teacher_classes_own on teacher_classes for select using (teacher_id = auth.uid());
create policy teacher_classes_admin on teacher_classes for all
  using (is_admin() and class_id in (select id from classes)) with check (is_admin() and class_id in (select id from classes));

-- ---------- results and remarks ----------
create policy results_leadership_read on results for select
  using (my_role() in ('admin','head_of_school') and student_id in (select id from students));
create policy results_teacher_read on results for select
  using (my_role() in ('teacher','class_teacher') and student_id in (select my_students()));
create policy results_admin_write on results for all
  using (is_admin() and student_id in (select id from students))
  with check (is_admin() and student_id in (select id from students));

create policy remarks_parent_published on term_remarks for select
  using (student_id in (select my_children()) and exists (
    select 1 from results r where r.student_id = term_remarks.student_id and r.term_id = term_remarks.term_id and r.published));
create policy remarks_leadership_read on term_remarks for select
  using (my_role() in ('admin','head_of_school') and student_id in (select id from students));
create policy remarks_teacher_read on term_remarks for select
  using (my_role() in ('teacher','class_teacher') and student_id in (select my_students()));
create policy remarks_admin_write on term_remarks for all
  using (is_admin() and student_id in (select id from students))
  with check (is_admin() and student_id in (select id from students));

-- ---------- fees ----------
create policy invoices_finance_read on invoices for select
  using (my_role() in ('admin','head_of_school','accounts') and student_id in (select id from students));
create policy invoices_finance_write on invoices for all
  using (my_role() in ('admin','accounts') and student_id in (select id from students))
  with check (my_role() in ('admin','accounts') and student_id in (select id from students));
create policy lines_finance_read on invoice_lines for select
  using (my_role() in ('admin','head_of_school','accounts') and invoice_id in (select id from invoices));
create policy lines_finance_write on invoice_lines for all
  using (my_role() in ('admin','accounts') and invoice_id in (select id from invoices))
  with check (my_role() in ('admin','accounts') and invoice_id in (select id from invoices));
create policy payments_finance_read on payments for select
  using (my_role() in ('admin','head_of_school','accounts') and invoice_id in (select id from invoices));
create policy payments_finance_insert on payments for insert
  with check (my_role() in ('admin','accounts') and recorded_by = auth.uid() and invoice_id in (select id from invoices));

-- ---------- announcements ----------
create policy ann_parent_read on announcements for select using (
  my_role() = 'parent' and school_id = my_school() and published_at <= now()
  and (audience_class_id is null or audience_class_id in (
    select e.class_id from enrolments e join academic_sessions s on s.id = e.session_id and s.is_current
    where e.student_id in (select my_children()))));
create policy ann_staff_read on announcements for select
  using (my_role() <> 'parent' and school_id = my_school());
create policy ann_leadership_write on announcements for all
  using (my_role() in ('admin','head_of_school') and school_id = my_school())
  with check (my_role() in ('admin','head_of_school') and school_id = my_school());
create policy ann_class_teacher_insert on announcements for insert
  with check (my_role() = 'class_teacher' and school_id = my_school() and author_id = auth.uid()
              and audience_class_id in (select my_class_ids()));

-- ---------- complaints ----------
create policy complaint_routes_admin on complaint_routes for all
  using (school_id = my_school() and is_admin()) with check (school_id = my_school() and is_admin());
create policy complaint_routes_assignee_read on complaint_routes for select
  using (school_id = my_school() and assignee_id = auth.uid());

drop policy if exists parent_sends_complaints on complaints;
create policy parent_sends_complaints on complaints for insert with check (
  my_role() = 'parent' and parent_id = auth.uid() and school_id = my_school()
  and status = 'received'
  and (student_id is null or student_id in (select my_children())));

create or replace function assign_complaint() returns trigger language plpgsql security definer set search_path = public as $$
begin
  select r.assignee_id into new.assignee_id from complaint_routes r
  where r.school_id = new.school_id and r.topic = new.topic;
  return new;
end $$;
create trigger complaint_assign before insert on complaints for each row execute function assign_complaint();

create policy complaints_assignee_read on complaints for select using (school_id = my_school() and assignee_id = auth.uid());
create policy complaints_leadership_read on complaints for select
  using (school_id = my_school() and my_role() in ('admin','head_of_school'));
create policy complaints_staff_update on complaints for update
  using (school_id = my_school() and (assignee_id = auth.uid() or my_role() in ('admin','head_of_school')))
  with check (school_id = my_school());
revoke update on complaints from authenticated;
grant update (status, assignee_id) on complaints to authenticated;

create policy replies_staff_read on complaint_replies for select
  using (my_role() <> 'parent' and complaint_id in (select id from complaints));
create policy replies_staff_insert on complaint_replies for insert
  with check (my_role() <> 'parent' and author_id = auth.uid() and complaint_id in (select id from complaints));

-- ---------- audit_log ----------
create policy audit_admin_read on audit_log for select using (school_id = my_school() and is_admin());
revoke insert, update, delete, truncate on audit_log from authenticated;

create or replace function audit_change() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into audit_log (school_id, user_id, action, table_name, record_id)
  values (my_school(), auth.uid(), lower(tg_op), tg_table_name, coalesce(to_jsonb(new) ->> 'id', to_jsonb(old) ->> 'id'));
  return coalesce(new, old);
end $$;

create trigger audit_results    after insert or update or delete on results    for each row execute function audit_change();
create trigger audit_payments   after insert or update or delete on payments   for each row execute function audit_change();
create trigger audit_invoices   after insert or update or delete on invoices   for each row execute function audit_change();
create trigger audit_students   after insert or update or delete on students   for each row execute function audit_change();
create trigger audit_profiles   after insert or update or delete on profiles   for each row execute function audit_change();
create trigger audit_complaints after insert or update or delete on complaints for each row execute function audit_change();
