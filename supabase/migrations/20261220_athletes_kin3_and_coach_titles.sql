-- 強化選手・指導者の更新（オーナーの指示）。site.ts の ATHLETES / COACHES と同じ内容。
-- どれも何度実行しても結果は同じ。
--
-- 1. 強化選手の「種目」に、近代五種（pentathlon）と近代３種（kin3）を選べるようにする。
--    強化選手規定に「近代五種」「近代３種」（日本選手権の成績が基準）を足したため。
alter table public.athletes drop constraint if exists athletes_discipline_check;
alter table public.athletes add constraint athletes_discipline_check
  check (discipline in ('pentathlon', 'kin3', 'fencing', 'obstacle', 'swimming', 'shooting', 'running'));

-- 2. 蒲生貴之: 水泳S指定 → 近代３種S指定。SASUKE甲子園の記録を外し、
--    「第13回近代３種日本選手権 優勝」を「近代３種日本選手権 高校の部 優勝（総合成績1位）」に直す。
--    50m 自由形の記録はそのまま残す。
update public.athletes
  set discipline = 'kin3',
      designation = '近代３種S指定',
      records = '[{"event":"近代３種日本選手権 高校の部","time":"優勝（総合成績1位）"}]'::jsonb
        || coalesce(
             (select jsonb_agg(r) from jsonb_array_elements(records) r
               where r->>'event' not in ('第13回近代３種日本選手権', '第3回SASUKE甲子園', '近代３種日本選手権 高校の部')),
             '[]'::jsonb),
      updated_at = now()
  where name = '蒲生貴之';

-- 3. 岡部安司朗を近代３種S指定で追加。蒲生貴之（0）と西川陽治（10）のあいだに出す。
insert into public.athletes (name, discipline, designation, records, sort_order, is_published)
  select '岡部安司朗', 'kin3', '近代３種S指定',
         '[{"event":"近代３種日本選手権 一般の部","time":"準優勝"}]'::jsonb, 5, true
  where not exists (select 1 from public.athletes where name = '岡部安司朗');

-- 4. 宮下裕策: 肩書き「メディカルアドバイザー」→「メディカル・パフォーマンスコーチ」
update public.coaches
  set title = 'メディカル・パフォーマンスコーチ', updated_at = now()
  where name = '宮下裕策' and title <> 'メディカル・パフォーマンスコーチ';
