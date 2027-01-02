-- 強化選手に太田優を近代３種S指定で追加する（オーナーの指示）。site.ts の ATHLETES と同じ内容。
-- 一般の部の優勝なので、蒲生貴之（0）と岡部安司朗（一般の部 準優勝・5）のあいだに出す。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
insert into public.athletes (name, discipline, designation, records, sort_order, is_published)
  select '太田優', 'kin3', '近代３種S指定',
         '[{"event":"近代３種日本選手権 一般の部","time":"優勝"}]'::jsonb, 3, true
  where not exists (select 1 from public.athletes where name = '太田優');
