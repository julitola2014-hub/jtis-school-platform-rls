-- Tests for school-platform-admin-profiles-rpc.sql. Run AFTER school-platform-seed-test.sql (needs its data and test.as_user).
-- Adds a second synthetic school so cross-school attempts can be tested. All data is invented.

insert into schools (id, name) values ('99999999-9999-9999-9999-999999999999', 'Other Test School');
insert into profiles (id, school_id, role, full_name, phone) values
 ('cccccccc-0000-0000-0000-000000000001','99999999-9999-9999-9999-999999999999','admin','Other School Admin','+2340000000201'),
 ('cccccccc-0000-0000-0000-000000000002','99999999-9999-9999-9999-999999999999','teacher','Other School Teacher','+2340000000202');

-- 1. A non-admin cannot call admin_set_profile_role, and nothing changes. Also: anonymous cannot even execute it.
do $$ declare m text; r user_role; u uuid;
begin
  foreach u in array array['aaaaaaaa-0000-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000002']::uuid[] loop
    perform test.as_user(u);
    m := null;
    begin perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000001', 'head_of_school'); exception when others then m := sqlerrm; end;
    assert m = 'Only admin can change user roles', 'non-admin ' || u || ' result: ' || coalesce(m, 'SUCCEEDED');
    reset role;
  end loop;
  select role into r from profiles where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  assert r = 'class_teacher', 'target role changed to ' || r;
  execute 'set local role anon'; m := null;
  begin perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000001', 'head_of_school'); exception when others then m := sqlerrm; end;
  assert m like 'permission denied%', 'anon call result: ' || coalesce(m, 'SUCCEEDED');
  reset role; end $$;

-- 2. An admin cannot touch a user from another school, through any of the three functions, and both directions are blocked.
--    Control: the same admin can change a user in their own school.
do $$ declare m text; r user_role; a boolean; n text; r2 user_role;
begin
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');             -- admin of the first school
  m := null; begin perform admin_set_profile_role('cccccccc-0000-0000-0000-000000000002', 'admin'); exception when others then m := sqlerrm; end;
  assert m = 'Target profile not found in your school', 'cross-school role: ' || coalesce(m, 'SUCCEEDED');
  m := null; begin perform admin_set_profile_active('cccccccc-0000-0000-0000-000000000002', false); exception when others then m := sqlerrm; end;
  assert m = 'Target profile not found in your school', 'cross-school active: ' || coalesce(m, 'SUCCEEDED');
  m := null; begin perform admin_update_profile_contact('cccccccc-0000-0000-0000-000000000002', 'Hijacked', '+2349990000000', 'x@example.com'); exception when others then m := sqlerrm; end;
  assert m = 'Target profile not found in your school', 'cross-school contact: ' || coalesce(m, 'SUCCEEDED');
  reset role;
  perform test.as_user('cccccccc-0000-0000-0000-000000000001');             -- admin of the other school, reaching back
  m := null; begin perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000001', 'admin'); exception when others then m := sqlerrm; end;
  assert m = 'Target profile not found in your school', 'reverse cross-school role: ' || coalesce(m, 'SUCCEEDED');
  reset role;
  select role, active, full_name into r, a, n from profiles where id = 'cccccccc-0000-0000-0000-000000000002';
  assert r = 'teacher' and a and n = 'Other School Teacher', 'other school user was altered';
  select role into r2 from profiles where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  assert r2 = 'class_teacher', 'first school user was altered';
  -- control
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000001', 'head_of_school');
  perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000001', 'class_teacher');
  reset role; end $$;

-- 3. An admin cannot deactivate or demote themselves. Controls: they can deactivate someone else, and that user loses access at once.
do $$ declare m text; a boolean; n int;
begin
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  m := null; begin perform admin_set_profile_active('bbbbbbbb-0000-0000-0000-000000000003', false); exception when others then m := sqlerrm; end;
  assert m = 'Cannot deactivate your own admin account', 'self-deactivate: ' || coalesce(m, 'SUCCEEDED');
  m := null; begin perform admin_set_profile_role('bbbbbbbb-0000-0000-0000-000000000003', 'teacher'); exception when others then m := sqlerrm; end;
  assert m = 'Cannot remove your own admin role', 'self-demote: ' || coalesce(m, 'SUCCEEDED');
  reset role;
  select active into a from profiles where id = 'bbbbbbbb-0000-0000-0000-000000000003';
  assert a, 'admin ended up inactive';
  -- control: deactivate the class teacher, who then sees no results
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  perform admin_set_profile_active('bbbbbbbb-0000-0000-0000-000000000001', false);
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000001');
  select count(*) into n from results;                                     assert n = 0, 'deactivated teacher still sees results: ' || n;
  reset role;
  perform test.as_user('bbbbbbbb-0000-0000-0000-000000000003');
  perform admin_set_profile_active('bbbbbbbb-0000-0000-0000-000000000001', true);
  reset role; end $$;

select 'ADMIN RPC TESTS PASSED' as result;
