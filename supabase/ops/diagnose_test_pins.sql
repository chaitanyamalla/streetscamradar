-- ---------------------------------------------------------------------------
-- Are the sample pins actually reaching the public map?
--
-- Seeding them says they are in the table. It does not say a signed-out
-- visitor can see them, and since the reports went in there are two newer
-- things between the table and the map: the per-country locks, which can hide
-- a whole country's reports, and the level weighting, which sorts the sample
-- and could in principle drop a weightless row off the end of it.
--
-- So this asks the question the way the browser asks it: as the anon role,
-- through public_sample_reports, over a small box around each seeded pin —
-- the same call app.js makes when the map is zoomed in far enough for
-- individual pins.
--
-- Reads only. Prints counts, cities and lock scopes; never a description, an
-- address, an email or a reporter id — this log is public.
--
-- Run: Database workflow, file = supabase/ops/diagnose_test_pins.sql
-- ---------------------------------------------------------------------------

\echo '== how many sample rows are in the table =='
select count(*) as sample_rows,
       min(happened_at)::date as oldest,
       max(happened_at)::date as newest,
       count(*) filter (where happened_at < now() - interval '7 days') as outside_window
  from public.reports where id::text like '7e57da7a%';

\echo ''
\echo '== locks in force (scope and country only) =='
select country_code, scopes, (until is null) as permanent, until
  from public.country_locks
 where until is null or until > now()
 order by country_code;

\echo ''
\echo '== what a signed-out visitor sees at each pin =='
begin;
set local role anon;

select v.country_code,
       v.city,
       count(s.id) filter (where s.id::text like '7e57da7a%') as sample_pins_visible,
       count(s.id)                                           as rows_returned,
       coalesce(max(s.total_in_view), 0)                     as total_in_view
  from (values
    (48.8584, 2.2945, 'FR', 'Paris'),
    (48.8867, 2.3431, 'FR', 'Paris'),
    (41.3809, 2.1730, 'ES', 'Barcelona'),
    (41.8902, 12.4922, 'IT', 'Rome'),
    (41.9010, 12.5020, 'IT', 'Rome'),
    (45.4341, 12.3388, 'IT', 'Venice'),
    (50.0865, 14.4114, 'CZ', 'Prague'),
    (52.3731, 4.8926, 'NL', 'Amsterdam'),
    (38.7139, -9.1334, 'PT', 'Lisbon'),
    (52.5219, 13.4132, 'DE', 'Berlin'),
    (51.5103, -0.1300, 'GB', 'London'),
    (41.0055, 28.9769, 'TR', 'Istanbul'),
    (31.6258, -7.9891, 'MA', 'Marrakesh'),
    (29.9773, 31.1325, 'EG', 'Cairo'),
    (13.7500, 100.4913, 'TH', 'Bangkok'),
    (-8.7180, 115.1686, 'ID', 'Bali'),
    (28.6315, 77.2167, 'IN', 'Delhi'),
    (35.6595, 139.7005, 'JP', 'Tokyo'),
    (40.7580, -73.9855, 'US', 'New York'),
    (19.4326, -99.1332, 'MX', 'Mexico City'),
    (-22.9711, -43.1822, 'BR', 'Rio de Janeiro'),
    (-34.6345, -58.3631, 'AR', 'Buenos Aires'),
    (-33.9036, 18.4204, 'ZA', 'Cape Town'),
    (-33.8610, 151.2100, 'AU', 'Sydney')
       ) as v(lat, lng, country_code, city)
  -- LEFT, deliberately: a cross join would drop the city whose pin is
  -- hidden, which is the only row this query exists to find.
  left join lateral public.public_sample_reports(
         v.lat - 0.05, v.lng - 0.05, v.lat + 0.05, v.lng + 0.05, 7) s on true
 group by v.country_code, v.city, v.lat, v.lng
 order by sample_pins_visible, v.country_code, v.city;

commit;

\echo ''
\echo '== control: a box with nothing in it must come back empty =='
-- Without this the check above is worth nothing. Every row of it said "1", and
-- a query that cannot say "0" would have said "1" just the same - that is how
-- the cross join spelling of it passed in the first place. So: the same call,
-- as the same role, over empty South Atlantic ocean. It must print 0 and it
-- must still print a ROW, which is what proves the LEFT join kept a city whose
-- pin was hidden rather than dropping it.
begin;
set local role anon;
select 'empty ocean (0, -25)' as box,
       count(s.id) filter (where s.id::text like '7e57da7a%') as sample_pins_visible,
       count(s.id) as rows_returned
  from (values (0.0, -25.0)) as v(lat, lng)
  left join lateral public.public_sample_reports(
         v.lat - 0.05, v.lng - 0.05, v.lat + 0.05, v.lng + 0.05, 7) s on true;
commit;

\echo ''
\echo '== verdict =='
begin;
set local role anon;
select count(*) filter (where seen > 0) as pins_visible,
       count(*) filter (where seen = 0) as pins_hidden
  from (
    select (select count(*)
              from public.public_sample_reports(
                     v.lat - 0.05, v.lng - 0.05, v.lat + 0.05, v.lng + 0.05, 7) s
             where s.id::text like '7e57da7a%') as seen
      from (values
    (48.8584, 2.2945, 'FR', 'Paris'),
    (48.8867, 2.3431, 'FR', 'Paris'),
    (41.3809, 2.1730, 'ES', 'Barcelona'),
    (41.8902, 12.4922, 'IT', 'Rome'),
    (41.9010, 12.5020, 'IT', 'Rome'),
    (45.4341, 12.3388, 'IT', 'Venice'),
    (50.0865, 14.4114, 'CZ', 'Prague'),
    (52.3731, 4.8926, 'NL', 'Amsterdam'),
    (38.7139, -9.1334, 'PT', 'Lisbon'),
    (52.5219, 13.4132, 'DE', 'Berlin'),
    (51.5103, -0.1300, 'GB', 'London'),
    (41.0055, 28.9769, 'TR', 'Istanbul'),
    (31.6258, -7.9891, 'MA', 'Marrakesh'),
    (29.9773, 31.1325, 'EG', 'Cairo'),
    (13.7500, 100.4913, 'TH', 'Bangkok'),
    (-8.7180, 115.1686, 'ID', 'Bali'),
    (28.6315, 77.2167, 'IN', 'Delhi'),
    (35.6595, 139.7005, 'JP', 'Tokyo'),
    (40.7580, -73.9855, 'US', 'New York'),
    (19.4326, -99.1332, 'MX', 'Mexico City'),
    (-22.9711, -43.1822, 'BR', 'Rio de Janeiro'),
    (-34.6345, -58.3631, 'AR', 'Buenos Aires'),
    (-33.9036, 18.4204, 'ZA', 'Cape Town'),
    (-33.8610, 151.2100, 'AU', 'Sydney')
           ) as v(lat, lng, country_code, city)
  ) each;
commit;
