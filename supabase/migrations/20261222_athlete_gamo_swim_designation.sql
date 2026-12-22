-- 蒲生貴之: 近代３種S指定に加えて、水泳S指定も残す（オーナーの指示）。site.ts の ATHLETES と同じ内容。
-- 指定が複数あるときは「・」で区切る（強化選手ページでは別々のバッジで出す）。
-- 置き換えなので、何度実行しても結果は同じ。
update public.athletes
  set designation = '近代３種S指定・水泳S指定', updated_at = now()
  where name = '蒲生貴之' and designation <> '近代３種S指定・水泳S指定';
