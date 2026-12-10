-- 指導者の更新（オーナーの指示）。site.ts の COACHES と同じ内容。
-- 小路瑛: 「近代３種日本選手権優勝」→「近代３種日本選手権　通算５回優勝」
-- 加藤修平: 近代五種コーチとして追加。小路瑛（10）と宮下裕策（20）のあいだに出す。
-- どちらも何度実行しても結果は同じ。
update public.coaches
  set bio = array_replace(bio, '近代３種日本選手権優勝', '近代３種日本選手権　通算５回優勝'), updated_at = now()
  where name = '小路瑛' and '近代３種日本選手権優勝' = any (bio);

insert into public.coaches (name, title, bio, sort_order, is_published)
  select '加藤修平', '近代五種コーチ', array['近代五種日本選手権出場'], 15, true
  where not exists (select 1 from public.coaches where name = '加藤修平');
