-- School platform: synthetic seed and parent-isolation tests.
-- All names, phones and scores are invented. Never load real student data into a test database.
-- Run order: schema.sql, rls-staff.sql, rls-hardening.sql, rls-hardening-fix.sql, then this file.
-- Run as the database owner (the owner bypasses RLS to seed). Tests 9 and 10 fail without the hardening patch.
-- "10 rows" means exactly 10 rows in results. The supporting rows are the minimum needed to make them meaningful.
--
-- Cast:  Parent A has students A1 and A2.  Parent B has student B1.  One class teacher, one accounts user, one admin.
-- Results: Term 1 published for all three students (6 rows). Term 2: A1 Maths and B1 Maths published,
--          A1 English and B1 English NOT published (4 rows).

begin;

insert into schools (id, name) values ('11111111-1111-1111-1111-111111111111', 'Test School');

insert into profiles (id, school_id, role, full_name, phone) values
 ('aaaaaaaa-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','parent','Test Parent A','+2340000000001'),
 ('aaaaaaaa-0000-0000-0000-000000000002','11111111-1111-1111-1111-111111111111','parent','Test Parent B','+2340000000002'),
 ('bbbbbbbb-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','class_teacher','Test Class Teacher','+2340000000101'),
 ('bbbbbbbb-0000-0000-0000-000000000002','11111111-1111-1111-1111-111111111111','accounts','Test Accounts','+2340000000102'),
 ('bbbbbbbb-0000-0000-0000-000000000003','11111111-1111-1111-1111-111111111111','admin','Test Admin','+2340000000103');

insert into academic_sessions (id, school_id, label, is_current) values
 ('22222222-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','TEST 1',true);
insert into terms (id, session_id, term_no) values
 ('33333333-0000-0000-0000-000000000001','22222222-0000-0000-0000-000000000001',1),
 ('33333333-0000-0000-0000-000000000002','22222222-0000-0000-0000-000000000001',2);

insert into classes (id, school_id, name, level, class_teacher_id) values
 ('44444444-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','Test Class','secondary','bbbbbbbb-0000-0000-0000-000000000001');
insert into subjects (id, school_id, name) values
 ('55555555-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','Maths'),
 ('55555555-0000-0000-0000-000000000002','11111111-1111-1111-1111-111111111111','English');

insert into students (id, school_id, admission_no, full_name) values
 ('66666666-0000-0000-0000-0000000000a1','11111111-1111-1111-1111-111111111111','T-A1','Test Student A1'),
 ('66666666-0000-0000-0000-0000000000a2','11111111-1111-1111-1111-111111111111','T-A2','Test Student A2'),
 ('66666666-0000-0000-0000-0000000000b1','11111111-1111-1111-1111-111111111111','T-B1','Test Student B1');
insert into guardians (id, school_id, user_id) values
 ('77777777-0000-0000-0000-00000000000a','11111111-1111-1111-1111-111111111111','aaaaaaaa-0000-0000-0000-000000000001'),
 ('77777777-0000-0000-0000-00000000000b','11111111-1111-1111-1111-111111111111','aaaaaaaa-0000-0000-0000-000000000002');
insert into student_guardians values
 ('66666666-0000-0000-0000-0000000000a1','77777777-0000-0000-0000-00000000000a'),
 ('66666666-0000-0000-0000-0000000000a2','77777777-0000-0000-0000-00000000000a'),
 ('66666666-0000-0000-0000-0000000000b1','77777777-0000-0000-0000-00000000000b');
insert into enrolments values
 ('66666666-0000-0000-0000-0000000000a1','22222222-0000-0000-0000-000000000001','44444444-0000-0000-0000-000000000001'),
 ('66666666-0000-0000-0000-0000000000a2','22222222-0000-0000-0000-000000000001','44444444-0000-0000-0000-000000000001'),
 ('66666666-0000-0000-0000-0000000000b1','22222222-0000-0000-0000-000000000001','44444444-0000-0000-0000-000000000001');

-- The 10 result rows: (student, subject, term, ca1, ca2, exam, published)
insert into results (student_id, subject_id, term_id, ca1, ca2, exam, published) values
 ('66666666-0000-0000-0000-0000000000a1','55555555-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000001',15,14,40,true),
 ('66666666-0000-0000-0000-0000000000a1','55555555-0000-0000-0000-000000000002','33333333-0000-0000-0000-000000000001',16,15,42,true),
 ('66666666-0000-0000-0000-0000000000a2','55555555-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000001',12,11,35,true),
 ('66666666-0000-0000-0000-0000000000a2','55555555-0000-0000-0000-000000000002','33333333-0000-0000-0000-000000000001',13,12,38,true),
 ('66666666-0000-0000-0000-0000000000b1','55555555-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000001',18,17,50,true),
 ('66666666-0000-0000-0000-0000000000b1','55555555-0000-0000-0000-000000000002','33333333-0000-0000-0000-000000000001',17,16,48,true),
 ('66666666-0000-0000-0000-0000000000a1','55555555-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000002',17,16,45,true),
 ('66666666-0000-0000-0000-0000000000a1','55555555-0000-0000-0000-000000000002','33333333-0000-0000-0000-000000000002',18,17,44,false),
 ('66666666-0000-0000-0000-0000000000b1','55555555-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000002',19,18,52,true),
 ('66666666-0000-0000-0000-0000000000b1','55555555-0000-0000-0000-000000000002','33333333-0000-0000-0000-000000000002',18,17,50,false);

insert into complaint_routes (school_id, topic, assignee_id) values
 ('11111111-1111-1111-1111-111111111111','Fees','bbbbbbbb-0000-0000-0000-000000000002');

commit;

-- =====================================================================
-- Isolation tests. Each block raises an exception on failure.
-- as_user() sets the signed-in user and switches to the restricted role, for the current transaction only.
-- =====================================================================
create schema if not exists test;
create or replace function test.as_user(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p::text, ''), true);
  perform set_config('request.jwt.claims', json_build_object('sub', p)::text, true);
  execute 'set local role authenticated';
end $$;

-- 1. Parent A sees exactly her own 5 published results; Parent B sees exactly his 3.
do $$ declare n int; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  select count(*) into n from results;                         assert n = 5, 'parent A results: ' || n;
  select count(*) into n from results where student_id = '66666666-0000-0000-0000-0000000000b1'; assert n = 0, 'parent A sees B1 results';
  select count(*) into n from results where not published;     assert n = 0, 'parent A sees unpublished results';
  reset role;
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000002');
  select count(*) into n from results;                         assert n = 3, 'parent B results: ' || n;
  reset role; end $$;

-- 2. The cumulative view obeys the same rules, and Term 2 is the average of Term 1 and Term 2.
do $$ declare n int; c int; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  select count(*) into n from result_cumulative;               assert n = 5, 'view rows for A: ' || n;
  select cumulative_score into c from result_cumulative
    where student_id = '66666666-0000-0000-0000-0000000000a1' and term_no = 2
      and subject_id = '55555555-0000-0000-0000-000000000001'; assert c = round((69 + 78) / 2.0), 'cumulative: ' || c;
  reset role; end $$;

-- 3. Parent A cannot see Parent B, B's child, or the links between them.
do $$ declare n int; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  select count(*) into n from students;                        assert n = 2, 'students visible: ' || n;
  select count(*) into n from profiles;                        assert n = 1, 'profiles visible: ' || n;
  select count(*) into n from guardians;                       assert n = 1, 'guardians visible: ' || n;
  select count(*) into n from student_guardians;               assert n = 2, 'links visible: ' || n;
  select count(*) into n from enrolments;                      assert n = 2, 'enrolments visible: ' || n;
  reset role; end $$;

-- 4. A parent cannot promote herself or move school.
do $$ declare failed boolean := false; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  begin update profiles set role = 'admin' where id = auth.uid(); exception when others then failed := true; end;
  assert failed, 'parent was able to change her own role';
  reset role; end $$;

-- 5. Complaints: own works, forging another parent or another child fails, status and assignee cannot be set.
do $$ declare failed boolean; n int; a uuid; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  insert into complaints (school_id, parent_id, student_id, topic, message)
    values ('11111111-1111-1111-1111-111111111111', auth.uid(), '66666666-0000-0000-0000-0000000000a1', 'Fees', 'Sample complaint text here.');
  select assignee_id into a from complaints;                   assert a = 'bbbbbbbb-0000-0000-0000-000000000002', 'routing did not assign the bursar';
  failed := false; begin insert into complaints (school_id, parent_id, topic, message)
    values ('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-0000-0000-0000-000000000002', 'Fees', 'Forged as parent B.'); exception when others then failed := true; end;
  assert failed, 'forged parent_id was accepted';
  failed := false; begin insert into complaints (school_id, parent_id, student_id, topic, message)
    values ('11111111-1111-1111-1111-111111111111', auth.uid(), '66666666-0000-0000-0000-0000000000b1', 'Fees', 'About someone else''s child.'); exception when others then failed := true; end;
  assert failed, 'complaint about another family''s child was accepted';
  failed := false; begin insert into complaints (school_id, parent_id, topic, message, status)
    values ('11111111-1111-1111-1111-111111111111', auth.uid(), 'Fees', 'Trying to pre-close this.', 'closed'); exception when others then failed := true; end;
  assert failed, 'parent set status to closed';
  reset role;
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000002');
  select count(*) into n from complaints;                      assert n = 0, 'parent B sees parent A complaint';
  reset role; end $$;

-- 6. Staff scopes: class teacher reads results but not fees; accounts reads fees but not results; admin reads all.
do $$ declare n int; begin
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000001');
  select count(*) into n from results;                         assert n = 10, 'class teacher results: ' || n;
  select count(*) into n from invoices;                        assert n = 0, 'class teacher sees invoices';
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000002');
  select count(*) into n from results;                         assert n = 0, 'accounts sees results: ' || n;
  select count(*) into n from complaints;                      assert n = 1, 'assigned bursar sees the Fees complaint: ' || n;
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  select count(*) into n from results;                         assert n = 10, 'admin results: ' || n;
  reset role; end $$;

-- 7. audit_log: parent sees nothing and cannot write; admin sees the trail of the seed and the complaint.
do $$ declare n int; failed boolean := false; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  select count(*) into n from audit_log;                       assert n = 0, 'parent reads audit_log';
  begin insert into audit_log (action, table_name) values ('x', 'y'); exception when others then failed := true; end;
  assert failed, 'parent wrote to audit_log';
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  select count(*) into n from audit_log;                       assert n >= 1, 'admin sees no audit rows';
  failed := false; begin delete from audit_log; exception when others then failed := true; end;
  assert failed, 'admin could delete audit rows';
  reset role; end $$;

-- 8. No session at all (anonymous) reads nothing.
do $$ declare failed boolean := false; n int; begin
  execute 'set local role anon';
  begin select count(*) into n from results; exception when others then failed := true; end;
  assert failed, 'anon could query results';
  reset role; end $$;

-- 9. Only leadership can reassign a complaint. The assigned bursar cannot, and a failed attempt changes nothing.
--    Needs school-platform-rls-hardening.sql. Controls: admin can reassign to active staff, but not to a parent.
do $$ declare failed boolean := false; a uuid; cid uuid; begin
  select id into cid from complaints limit 1;                  -- read as owner, before switching role
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000002'); -- the assigned bursar
  begin update complaints set assignee_id = 'bbbbbbbb-0000-0000-0000-000000000001' where id = cid;
  exception when others then failed := true; end;
  assert failed, 'non-leadership assignee reassigned a complaint';
  select assignee_id into a from complaints where id = cid;    assert a = 'bbbbbbbb-0000-0000-0000-000000000002', 'assignee changed after a failed attempt';
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003'); -- admin
  update complaints set assignee_id = 'bbbbbbbb-0000-0000-0000-000000000001' where id = cid;
  select assignee_id into a from complaints where id = cid;    assert a = 'bbbbbbbb-0000-0000-0000-000000000001', 'admin could not reassign';
  failed := false;
  begin update complaints set assignee_id = 'aaaaaaaa-0000-0000-0000-000000000001' where id = cid;
  exception when others then failed := true; end;
  assert failed, 'admin assigned a complaint to a parent';
  reset role; end $$;

-- 10. A parent cannot change her own phone or active flag. Changing her name still works.
do $$ declare failed boolean; p text; begin
  perform test.as_user('aaaaaaaa-0000-0000-0000-000000000001');
  failed := false;
  begin update profiles set phone = '+2349999999999' where id = auth.uid(); exception when others then failed := true; end;
  assert failed, 'parent changed her own phone';
  failed := false;
  begin update profiles set active = false where id = auth.uid(); exception when others then failed := true; end;
  assert failed, 'parent changed her own active flag';
  update profiles set full_name = 'Test Parent A (renamed)' where id = auth.uid();
  reset role;
  select phone into p from profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001';
  assert p = '+2340000000001', 'phone is now ' || p;
  select full_name into p from profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001';
  assert p = 'Test Parent A (renamed)', 'name update did not apply'; end $$;

select 'ALL ISOLATION TESTS PASSED' as result;
