-- 強化選手の蒲生貴之選手の実績に「第3回SASUKE甲子園 ベスト4」を足す（オーナーの指示）。
-- 「第13回近代３種日本選手権 優勝」のすぐ下（2番目）に入れる。site.ts の ATHLETES と同じ内容。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
update public.athletes
  set records = jsonb_insert(records, '{1}', '{"event":"第3回SASUKE甲子園","time":"ベスト4"}'::jsonb),
      updated_at = now()
  where name = '蒲生貴之'
    and not records @> '[{"event":"第3回SASUKE甲子園"}]'::jsonb;
