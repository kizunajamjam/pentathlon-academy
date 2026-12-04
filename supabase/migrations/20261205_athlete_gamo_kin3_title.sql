-- 強化選手の蒲生貴之選手の実績に「第13回近代３種日本選手権 優勝」を足す（オーナーの指示）。
-- 今ある記録（50m 自由形）より上に出すため、配列の先頭に入れる。site.ts の ATHLETES と同じ内容。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
update public.athletes
  set records = '[{"event":"第13回近代３種日本選手権","time":"優勝"}]'::jsonb || records,
      updated_at = now()
  where name = '蒲生貴之'
    and not records @> '[{"event":"第13回近代３種日本選手権"}]'::jsonb;
