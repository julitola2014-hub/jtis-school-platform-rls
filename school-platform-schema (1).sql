-- School platform: Phase 1 schema (PostgreSQL, written for Supabase-style row level security)
-- STATUS: draft. Not yet run against a database. Have it reviewed and tested before real data is loaded.
-- Open items from the spec: exam maximum (60) is unconfirmed; one wording per grade is still to be chosen.

create extension if not exists pgcrypto;

-- ---------- Core ----------
create type user_role as enum ('parent','teacher','class_teacher','accounts','head_of_school','admin');
create type level_kind as enum ('nursery_primary','secondary');

create table schools (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text, phone text, email text,
  created_at timestamptz not null default now()
);

-- One row per login. id matches the auth user id.
create table profiles (
  id uuid primary key,
  school_id uuid not null references schools(id),
  role user_role not null,
  full_name text not null,
  phone text unique,
  email text,
  active boolean not null default true,
  last_login timestamptz,
  created_at timestamptz not null default now()
);

create table academic_sessions (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  label text not null,                      -- e.g. 2025/2026, set in settings, never hand-typed on a card
  unique (school_id, label)
);

create table terms (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references academic_sessions(id),
  term_no smallint not null check (term_no between 1 and 3),
  starts_on date, ends_on date, next_term_begins date,
  unique (session_id, term_no)
);

create table classes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  name text not null,                       -- e.g. Year 7
  level level_kind not null,
  class_teacher_id uuid references profiles(id),
  unique (school_id, name)
);

create table subjects (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  name text not null,
  unique (school_id, name)
);

-- Subject lists differ by class (13 in Year 7, 10 in Primary 3, and so on).
create table class_subjects (
  class_id uuid references classes(id),
  subject_id uuid references subjects(id),
  primary key (class_id, subject_id)
);

-- ---------- People ----------
create table students (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  admission_no text not null,
  full_name text not null,
  date_of_birth date,
  gender text,
  boarder boolean not null default false,
  status text not null default 'active',
  unique (school_id, admission_no)
);

create table guardians (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  user_id uuid unique references profiles(id),   -- the parent's login
  relationship text
);

create table student_guardians (
  student_id uuid references students(id),
  guardian_id uuid references guardians(id),
  primary key (student_id, guardian_id)
);

-- Enrolment history keeps every earlier term visible after a class change.
create table enrolments (
  student_id uuid references students(id),
  session_id uuid references academic_sessions(id),
  class_id uuid not null references classes(id),
  primary key (student_id, session_id)
);

-- ---------- Grading (settings, not code) ----------
create table grade_scales (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  level level_kind not null,
  unique (school_id, level)
);

create table grade_bands (
  scale_id uuid references grade_scales(id),
  min_score smallint not null check (min_score between 0 and 100),
  grade text not null,
  comment text not null,
  primary key (scale_id, min_score)
);

-- ---------- Results ----------
-- Stored once per student, subject and term. Never overwritten silently (see audit_log).
create table results (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references students(id),
  subject_id uuid not null references subjects(id),
  term_id uuid not null references terms(id),
  ca1 smallint not null check (ca1 between 0 and 20),
  ca2 smallint not null check (ca2 between 0 and 20),
  exam smallint not null check (exam between 0 and 60),   -- 60 to be confirmed
  term_total smallint generated always as (ca1 + ca2 + exam) stored,
  published boolean not null default false,
  unique (student_id, subject_id, term_id)
);

-- Cumulative score: average of the terms so far in the same session, rounded.
-- Term 1 = term total, Term 2 = average of T1 and T2, Term 3 = average of T1, T2, T3.
create view result_cumulative as
select r.id, r.student_id, r.subject_id, r.term_id, t.session_id, t.term_no,
       r.ca1, r.ca2, r.exam, r.term_total, r.published,
       round(avg(r.term_total) over (
         partition by r.student_id, r.subject_id, t.session_id
         order by t.term_no
         rows between unbounded preceding and current row))::int as cumulative_score
from results r join terms t on t.id = r.term_id;

-- The grade and comment come from the cumulative score, using the school's scale.
create function grade_for(p_scale uuid, p_score int)
returns table (grade text, comment text) language sql stable as $$
  select b.grade, b.comment from grade_bands b
  where b.scale_id = p_scale and b.min_score <= p_score
  order by b.min_score desc limit 1
$$;

create table term_remarks (
  student_id uuid references students(id),
  term_id uuid references terms(id),
  class_teacher_remark text,
  head_remark text,
  primary key (student_id, term_id)
);

-- ---------- Fees ----------
create table invoices (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references students(id),
  term_id uuid not null references terms(id),
  due_on date,
  unique (student_id, term_id)
);

create table invoice_lines (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references invoices(id),
  item text not null,
  amount_kobo bigint not null check (amount_kobo >= 0)   -- money as whole kobo, never floats
);

create table payments (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references invoices(id),
  amount_kobo bigint not null check (amount_kobo > 0),
  paid_on date not null,
  method text,
  gateway_ref text,
  recorded_by uuid references profiles(id)
);

-- ---------- Communication ----------
create table announcements (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  title text not null,
  body text not null,
  audience_class_id uuid references classes(id),         -- null = whole school
  published_at timestamptz,
  author_id uuid references profiles(id)
);

create table complaint_routes (                          -- topic -> who receives it (admin edits this)
  school_id uuid references schools(id),
  topic text,
  assignee_id uuid references profiles(id),
  primary key (school_id, topic)
);

create table complaints (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references schools(id),
  parent_id uuid not null references profiles(id),
  student_id uuid references students(id),
  topic text not null,
  message text not null check (length(trim(message)) >= 10),
  assignee_id uuid references profiles(id),
  status text not null default 'received' check (status in ('received','with_staff','answered','closed')),
  created_at timestamptz not null default now()
);

create table complaint_replies (
  id uuid primary key default gen_random_uuid(),
  complaint_id uuid not null references complaints(id),
  author_id uuid not null references profiles(id),
  body text not null,
  created_at timestamptz not null default now()
);

-- ---------- Audit ----------
create table audit_log (
  id bigint generated always as identity primary key,
  school_id uuid,
  user_id uuid,
  action text not null,                                  -- view, create, update, delete
  table_name text not null,
  record_id text,
  at timestamptz not null default now()
);

-- ---------- Access rules (row level security) ----------
-- Rule: access is enforced here, not only on screen. A parent must never read another family's child.
create function my_children() returns setof uuid language sql stable security definer as $$
  select sg.student_id from student_guardians sg
  join guardians g on g.id = sg.guardian_id
  where g.user_id = auth.uid()
$$;

create function my_role() returns user_role language sql stable security definer as $$
  select role from profiles where id = auth.uid()
$$;

alter table students enable row level security;
alter table results enable row level security;
alter table invoices enable row level security;
alter table invoice_lines enable row level security;
alter table payments enable row level security;
alter table complaints enable row level security;
alter table complaint_replies enable row level security;

create policy parent_own_students on students for select
  using (id in (select my_children()));
create policy parent_own_published_results on results for select
  using (published and student_id in (select my_children()));
create policy parent_own_invoices on invoices for select
  using (student_id in (select my_children()));
create policy parent_own_invoice_lines on invoice_lines for select
  using (invoice_id in (select i.id from invoices i where i.student_id in (select my_children())));
create policy parent_own_payments on payments for select
  using (invoice_id in (select i.id from invoices i where i.student_id in (select my_children())));
create policy parent_own_complaints on complaints for select using (parent_id = auth.uid());
create policy parent_sends_complaints on complaints for insert with check (parent_id = auth.uid());
create policy parent_reads_replies on complaint_replies for select
  using (complaint_id in (select id from complaints where parent_id = auth.uid()));
