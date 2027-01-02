-- ============================================================================
-- 本番 Supabase の初期設定（supabase/migrations/ の全ファイルを日付順につないだもの）
-- SQL Editor に全文を貼り付けて1回だけ実行する。2回目以降は実行しないこと（データが重複する）。
-- 作り直し: cat supabase/migrations/*.sql を日付順に連結する（このファイルは直接編集しない）
-- ============================================================================


-- ── 20260815_initial_schema.sql ──────────────────────────────────────────
-- ペンタスロンアカデミー HP の初期スキーマ
--
-- 公開サイトなので「誰でも読めるが、書けるのはスタッフだけ」が基本方針。
-- ただし お問い合わせ だけは逆で、匿名が insert でき、読めるのはスタッフだけ。
--
-- スタッフの判定は staff テーブルの allowlist で行う。
-- 「authenticated なら全員スタッフ」にしないのは、Supabase のサインアップを
-- 閉じ忘れた場合に誰でも編集できてしまうため。アカウント自体は Supabase の
-- ダッシュボードから発行し、その user_id をこの staff に登録して運用する。

-- ── スタッフ ─────────────────────────────────────────────────────────
create table public.staff (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

-- RLS ポリシーから参照する。security definer にしないと staff 自身の
-- RLS が再帰的に評価されて無限ループになる。
create function public.is_staff()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (select 1 from public.staff where user_id = auth.uid());
$$;

alter table public.staff enable row level security;

-- 自分の行だけ見えれば十分（管理画面で氏名を表示する用途）。
create policy staff_select on public.staff
  for select
  using (user_id = auth.uid());

-- ── お知らせ ─────────────────────────────────────────────────────────
create table public.news (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'notice'
    check (category in ('notice', 'report', 'media', 'recruit')),
  body text not null default '',
  -- 公開日時。未来の日時を入れておくと予約投稿になる。
  published_at timestamptz not null default now(),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index news_published_idx on public.news (is_published, published_at desc);

alter table public.news enable row level security;

-- 公開済みかつ公開日時が到来したものは誰でも読める。
create policy news_select_public on public.news
  for select
  using (is_published and published_at <= now());

-- スタッフは下書きも含めて全件読める（上のポリシーと OR で評価される）。
create policy news_select_staff on public.news
  for select
  using (public.is_staff());

create policy news_insert on public.news
  for insert
  with check (public.is_staff());

create policy news_update on public.news
  for update
  using (public.is_staff());

create policy news_delete on public.news
  for delete
  using (public.is_staff());

-- ── 練習スケジュール（毎週の繰り返し枠） ───────────────────────────
create table public.schedule_slots (
  id uuid primary key default gen_random_uuid(),
  -- 0=日曜 ... 6=土曜（JavaScript の Date.getDay() に合わせている）
  day_of_week smallint not null check (day_of_week between 0 and 6),
  -- 練習は基本的に選手と相談のうえで時間を決めるため、固定時刻を持たない枠がある。
  -- start_time / end_time は両方 null（個別に相談）か、両方入っているかのどちらか。
  start_time time,
  end_time time,
  -- クラス名も同様に任意。種目に当てはまらない活動名（コオーディネーション 等）にも使う。
  class_name text,
  discipline text
    -- 馬術は2028年ロス五輪から廃止され、オブスタクル(obstacle)に置き換わった
    check (discipline in ('fencing', 'obstacle', 'swimming', 'shooting', 'running')),
  location text,
  note text,
  -- 同じ曜日に複数枠があるときの並び順
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((start_time is null) = (end_time is null)),
  check (start_time is null or end_time > start_time)
);

create index schedule_slots_day_idx on public.schedule_slots (day_of_week, sort_order);

alter table public.schedule_slots enable row level security;

create policy schedule_slots_select_public on public.schedule_slots
  for select
  using (is_active);

create policy schedule_slots_select_staff on public.schedule_slots
  for select
  using (public.is_staff());

create policy schedule_slots_insert on public.schedule_slots
  for insert
  with check (public.is_staff());

create policy schedule_slots_update on public.schedule_slots
  for update
  using (public.is_staff());

create policy schedule_slots_delete on public.schedule_slots
  for delete
  using (public.is_staff());

-- ── 大会・イベント（日付が決まっている単発の予定） ─────────────────
create table public.events (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'competition'
    check (category in ('competition', 'trial', 'camp', 'openday')),
  starts_at timestamptz not null,
  ends_at timestamptz,
  location text,
  description text,
  -- 大会要項・申込ページ（協会サイトなど外部）へのリンク
  url text check (url is null or url ~ '^https?://'),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or ends_at >= starts_at)
);

create index events_starts_at_idx on public.events (is_published, starts_at);

alter table public.events enable row level security;

create policy events_select_public on public.events
  for select
  using (is_published);

create policy events_select_staff on public.events
  for select
  using (public.is_staff());

create policy events_insert on public.events
  for insert
  with check (public.is_staff());

create policy events_update on public.events
  for update
  using (public.is_staff());

create policy events_delete on public.events
  for delete
  using (public.is_staff());

-- ── お問い合わせ ─────────────────────────────────────────────────────
create table public.inquiries (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 100),
  email text not null check (char_length(email) between 3 and 254),
  phone text check (char_length(phone) <= 30),
  category text not null,
  message text not null check (char_length(message) between 1 and 2000),
  is_handled boolean not null default false,
  created_at timestamptz not null default now()
);

create index inquiries_created_at_idx on public.inquiries (created_at desc);

alter table public.inquiries enable row level security;

-- 匿名から送信できる。select は許可しないので、
-- アプリ側の insert では .select() を付けないこと
-- （付けると SELECT ポリシーも評価されて 42501 になる）。
create policy inquiries_insert_anon on public.inquiries
  for insert
  to anon, authenticated
  with check (true);

create policy inquiries_select_staff on public.inquiries
  for select
  using (public.is_staff());

create policy inquiries_update_staff on public.inquiries
  for update
  using (public.is_staff());

create policy inquiries_delete_staff on public.inquiries
  for delete
  using (public.is_staff());

-- ── updated_at の自動更新 ────────────────────────────────────────────
create function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger news_touch_updated_at
  before update on public.news
  for each row execute function public.touch_updated_at();

create trigger schedule_slots_touch_updated_at
  before update on public.schedule_slots
  for each row execute function public.touch_updated_at();

create trigger events_touch_updated_at
  before update on public.events
  for each row execute function public.touch_updated_at();

-- ── GRANT ────────────────────────────────────────────────────────────
-- 実際に通す/弾くの判断は RLS 側で行う。ここは入口の権限のみ。
grant select on table public.news, public.schedule_slots, public.events to anon;
grant insert on table public.inquiries to anon;

grant select, insert, update, delete on table
  public.news,
  public.schedule_slots,
  public.events,
  public.inquiries
to authenticated, service_role;

grant select on table public.staff to authenticated, service_role;


-- ── 20261004_content_tables.sql ──────────────────────────────────────────
-- 指導者・強化選手のテーブル化と、お知らせの画像
--
-- これまで lib/constants/site.ts に直書きしていた指導者と強化選手を、
-- 管理画面から更新できるようにする。既存の内容は末尾で初期データとして移す。

-- ── 指導者 ───────────────────────────────────────────────────────────
create table public.coaches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  -- 肩書き（カードのバッジに出す）
  title text not null,
  -- 経歴・実績を1行ずつ
  bio text[] not null default '{}',
  sort_order integer not null default 0,
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index coaches_sort_idx on public.coaches (is_published, sort_order);

-- ── 強化選手 ─────────────────────────────────────────────────────────
create table public.athletes (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  discipline text not null
    check (discipline in ('fencing', 'obstacle', 'swimming', 'shooting', 'running')),
  -- 強化選手規定のどの種目・ランクで指定されたか（例: 水泳S指定）
  designation text not null,
  -- [{"event": "50m 自由形（短水路）", "time": "24秒64"}]
  records jsonb not null default '[]'
    check (jsonb_typeof(records) = 'array'),
  sort_order integer not null default 0,
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index athletes_sort_idx on public.athletes (is_published, sort_order);

alter table public.coaches enable row level security;
alter table public.athletes enable row level security;

create policy coaches_select_public on public.coaches for select using (is_published);
create policy coaches_select_staff on public.coaches for select using (public.is_staff());
create policy coaches_insert on public.coaches for insert with check (public.is_staff());
create policy coaches_update on public.coaches for update using (public.is_staff());
create policy coaches_delete on public.coaches for delete using (public.is_staff());

create policy athletes_select_public on public.athletes for select using (is_published);
create policy athletes_select_staff on public.athletes for select using (public.is_staff());
create policy athletes_insert on public.athletes for insert with check (public.is_staff());
create policy athletes_update on public.athletes for update using (public.is_staff());
create policy athletes_delete on public.athletes for delete using (public.is_staff());

create trigger coaches_touch_updated_at
  before update on public.coaches
  for each row execute function public.touch_updated_at();

create trigger athletes_touch_updated_at
  before update on public.athletes
  for each row execute function public.touch_updated_at();

grant select on table public.coaches, public.athletes to anon;
grant select, insert, update, delete on table public.coaches, public.athletes
  to authenticated, service_role;

-- ── お知らせの画像 ───────────────────────────────────────────────────
alter table public.news add column image_url text
  check (image_url is null or image_url ~ '^https?://');

-- 画像の置き場。公開バケットなので URL を知っていれば誰でも見られる（お知らせ用途なので問題ない）。
-- 書き込みはスタッフのみ。
insert into storage.buckets (id, name, public)
values ('news-images', 'news-images', true)
on conflict (id) do nothing;

create policy news_images_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'news-images' and public.is_staff());

create policy news_images_update on storage.objects
  for update to authenticated
  using (bucket_id = 'news-images' and public.is_staff());

create policy news_images_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'news-images' and public.is_staff());

-- 現在コードに直書きされている内容を、そのまま初期データとして移す。
insert into public.coaches (name, title, bio, sort_order, is_published) values
  ('竹上譲一', 'S&Cコーチ', array['京都大学大学院理学研究科修士課程修了', '元 京都大学バスケットボール部 コーチ', '2026 HYROX OSAKA SINGLE OPEN 1:20:26', '2027 HYROX OSAKA SINGLE PRO', 'OCR100m日本選手権出場'], 0, true),
  ('小路瑛', '近代五種コーチ', array['大阪体育大学体育学部スポーツ教育学科卒業', '近代五種日本選手権出場', '近代三種日本選手権優勝', 'オリンピック有望選手育成指導者としてJOCより表彰（2013年）', '1500m 3分56秒34', 'JSPO公認陸上競技コーチ1', 'JSPO公認水泳上級教師', 'JSPO公認競泳コーチ3', 'JSPO公認フェンシングコーチ3', '日本オリンピックアカデミー会員'], 10, true),
  ('宮下裕策', 'メディカルアドバイザー', array['京都大学医学部医学科卒業', '京都大学医学部附属病院勤務', '脳神経外科専攻（令和9年度付）', '800m 1分57秒08', '西日本医科学生総合体育大会 800m優勝', '近江八幡駅伝競走大会優勝（区間賞）'], 20, true),
  ('山本隆世', 'オブスタクル・テクニカルコーチ', array['京都大学工学部建築学科3回生', '京大SASUKEサークル代表（第6代）', 'スパルタンレース完走'], 30, true),
  ('福島聡太', 'オブスタクル・スプリントコーチ', array['筑波大学医学群医学類5回生', '東日本医科学生総合体育大会 100m優勝', '100m 10秒50'], 40, true);

insert into public.athletes (name, discipline, designation, records, sort_order, is_published) values
  ('蒲生貴之', 'swimming', '水泳S指定', '[{"event":"50m 自由形（短水路）","time":"24秒64"}]'::jsonb, 0, true);



-- ── 20261005_inquiry_analytics.sql ──────────────────────────────────────────
-- お問い合わせの分析用の列と、匿名 insert の制限
--
-- 「どこから来た問い合わせか」「どれくらいで対応できたか」を後から集計できるようにする。

alter table public.inquiries
  -- 流入元。utm_source、なければリファラーのホスト名、どちらも無ければ null（直接訪問）
  add column source text check (char_length(source) <= 100),
  -- 最初に開いたページ（例: /schedule）
  add column landing_path text check (char_length(landing_path) <= 200),
  -- 対応済みにした日時。受信からの対応時間を測るために使う
  add column handled_at timestamptz;

-- 対応済みへ切り替わった時刻を自動で記録する（戻したら消す）
create function public.set_inquiry_handled_at()
returns trigger
language plpgsql
as $$
begin
  if new.is_handled and not old.is_handled then
    new.handled_at = now();
  elsif not new.is_handled then
    new.handled_at = null;
  end if;
  return new;
end;
$$;

create trigger inquiries_set_handled_at
  before update on public.inquiries
  for each row execute function public.set_inquiry_handled_at();

-- 匿名 insert の条件を厳しくする。
-- アプリを経由せず anon キーで直接 insert されても、
-- 対応済みの行や極端に長い値を入れられないようにする。
drop policy inquiries_insert_anon on public.inquiries;

create policy inquiries_insert_anon on public.inquiries
  for insert
  to anon, authenticated
  with check (
    not is_handled
    and handled_at is null
    and char_length(category) <= 100
  );


-- ── 20261006_add_athlete_nishikawa.sql ──────────────────────────────────────────
-- 強化選手に西川陽治（オブスタクルA指定）を追加する。
insert into public.athletes (name, discipline, designation, records, sort_order, is_published) values
  ('西川陽治', 'obstacle', 'オブスタクルA指定', '[{"event":"第2回OCR100m日本選手権 ユース","time":"7位"}]'::jsonb, 10, true);


-- ── 20261008_seed_events_schedule.sql ──────────────────────────────────────────
-- 大会・イベントと練習スケジュールの初期データ（app/src/lib/db/seed.ts と同じ内容）。
-- 本番の Supabase に入れておかないと、公開ページの該当欄が空になる。
-- 以後の追加・変更は管理画面から行う。

insert into public.events (title, category, starts_at, ends_at, location, description, url, is_published) values
  ('2026 ジュニア世界選手権大会派遣選考会 兼 シニア記録会', 'competition', '2026-04-28T15:00:00.000Z', null, null, '日本近代五種協会が主催した、ジュニア世界選手権の派遣選考会とシニア記録会です。', 'https://pentathlon.jp/news/%e3%80%90%e3%82%a8%e3%83%b3%e3%83%88%e3%83%aa%e3%83%bc%e5%8f%97%e4%bb%98%e4%b8%ad%e3%80%912026-%e3%82%b8%e3%83%a5%e3%83%8b%e3%82%a2%e4%b8%96%e7%95%8c%e9%81%b8%e6%89%8b%e5%a4%a7%e4%bc%9a%e6%a8%a9/', true),
  ('ブルジャンプCUP2026 第2回 滋賀県東近江市ラウンド', 'competition', '2026-05-23T15:00:00.000Z', null, '滋賀県東近江市', '日本近代五種協会が主催した近代３種のシリーズ戦です。', 'https://pentathlon.jp/news/%e8%bf%91%e4%bb%a33%e7%a8%ae%e3%82%b7%e3%83%aa%e3%83%bc%e3%82%ba%e3%80%8c%e3%83%96%e3%83%ab%e3%82%b8%e3%83%a3%e3%83%b3%e3%83%97cup2026%e3%80%8d%e9%96%8b%e5%82%ac%e6%b1%ba%e5%ae%9a/', true),
  ('ブルジャンプCUP2026 第3回 東京都立川市ラウンド', 'competition', '2026-06-27T15:00:00.000Z', null, '東京都立川市', '日本近代五種協会が主催した近代３種のシリーズ戦です。', 'https://pentathlon.jp/news/%e8%bf%91%e4%bb%a33%e7%a8%ae%e3%82%b7%e3%83%aa%e3%83%bc%e3%82%ba%e3%80%8c%e3%83%96%e3%83%ab%e3%82%b8%e3%83%a3%e3%83%b3%e3%83%97cup2026%e3%80%8d%e9%96%8b%e5%82%ac%e6%b1%ba%e5%ae%9a/', true),
  ('2026 ランキング戦（第1戦）', 'competition', '2026-07-04T15:00:00.000Z', null, null, '日本近代五種協会が主催したランキング戦です。', 'https://pentathlon.jp/news/2026ranking1/', true),
  ('ブルジャンプCUP2026 第4回 福島県棚倉町ラウンド', 'competition', '2026-09-26T15:00:00.000Z', null, '福島県棚倉町', '日本近代五種協会が主催した近代３種のシリーズ戦です。', 'https://pentathlon.jp/news/%e8%bf%91%e4%bb%a33%e7%a8%ae%e3%82%b7%e3%83%aa%e3%83%bc%e3%82%ba%e3%80%8c%e3%83%96%e3%83%ab%e3%82%b8%e3%83%a3%e3%83%b3%e3%83%97cup2026%e3%80%8d%e9%96%8b%e5%82%ac%e6%b1%ba%e5%ae%9a/', true),
  ('2026 ランキング戦（第2戦）', 'competition', '2026-10-11T15:00:00.000Z', null, null, '日本近代五種協会が主催するランキング戦です。エントリー方法や実施要項は協会サイトの記事をご確認ください。', 'https://pentathlon.jp/news/2026ranking2/', true),
  ('第66回近代五種全日本選手権大会', 'competition', '2026-11-27T15:00:00.000Z', '2026-11-28T15:00:00.000Z', 'リソルの森メディカルトレーニングセンター（千葉県長生郡）', '日本近代五種協会が主催する近代五種の日本選手権です。エントリー方法や大会要項は協会サイトの記事をご確認ください。', 'https://pentathlon.jp/news/%E7%AC%AC%EF%BC%96%EF%BC%96%E5%9B%9E%E8%BF%91%E4%BB%A3%E4%BA%94%E7%A8%AE%E5%85%A8%E6%97%A5%E6%9C%AC%E9%81%B8%E6%89%8B%E6%A8%A9%E5%A4%A7%E4%BC%9A/', true),
  ('第13回近代３種日本選手権大会 兼 第20回JOCジュニアオリンピックカップ', 'competition', '2026-11-27T15:00:00.000Z', null, 'リソルの森メディカルトレーニングセンター（千葉県長生郡）', '日本近代五種協会が主催する近代３種の日本選手権です。エントリーの締切は2026年10月31日（土）23:59です。大会要項は協会サイトの記事をご確認ください。', 'https://pentathlon.jp/news/%E7%AC%AC%EF%BC%96%EF%BC%96%E5%9B%9E%E8%BF%91%E4%BB%A3%E4%BA%94%E7%A8%AE%E5%85%A8%E6%97%A5%E6%9C%AC%E9%81%B8%E6%89%8B%E6%A8%A9%E5%A4%A7%E4%BC%9A/', true);

insert into public.schedule_slots (day_of_week, start_time, end_time, class_name, discipline, location, note, sort_order, is_active) values
  (0, null, null, null, 'running', '森ノ宮キューズモールエアトラック', null, 1, true),
  (0, null, null, null, 'obstacle', '玉造公園', null, 2, true),
  (1, null, null, null, 'fencing', '無畏フェンシングクラブ', 'ファイティング', 1, true),
  (2, null, null, null, 'fencing', '無畏フェンシングクラブ', 'レッスン', 1, true),
  (3, null, null, 'コオーディネーション', null, '大阪城公園', null, 1, true),
  (4, null, null, null, 'running', '森ノ宮キューズモールエアトラック', null, 1, true),
  (5, null, null, null, 'fencing', '無畏フェンシングクラブ', 'レッスン', 1, true),
  (6, null, null, null, 'swimming', '尼崎スポーツの森', null, 1, true),
  (6, null, null, null, 'shooting', '門真市立総合体育館', null, 2, true);


-- ── 20261008_update_coach_bios.sql ──────────────────────────────────────────
-- 指導者の経歴を更新する（site.ts の COACHES と同じ内容）。
-- 竹上譲一: 「2027 HYROX OSAKA SINGLE PRO」を削除
update public.coaches
  set bio = array_remove(bio, '2027 HYROX OSAKA SINGLE PRO'), updated_at = now()
  where name = '竹上譲一';

-- 小路瑛: JOC表彰を一番下へ移動
update public.coaches
  set bio = array_append(
        array_remove(bio, 'オリンピック有望選手育成指導者としてJOCより表彰（2013年）'),
        'オリンピック有望選手育成指導者としてJOCより表彰（2013年）'),
      updated_at = now()
  where name = '小路瑛';


-- ── 20261009_kin3_notation.sql ──────────────────────────────────────────
-- 「近代三種」を正式表記の「近代３種」にそろえる（site.ts の COACHES と同じ内容）。
update public.coaches
  set bio = array_replace(bio, '近代三種日本選手権優勝', '近代３種日本選手権優勝'), updated_at = now()
  where '近代三種日本選手権優勝' = any (bio);


-- ── 20261014_security_hardening.sql ──────────────────────────────────────────
-- セキュリティの強化
--
-- 1. 管理者の判定（is_staff）に二段階認証を必須にする。
--    パスワードだけでログインしたセッション（aal1）では、お知らせ・大会・問い合わせなどを
--    読み書きできない。認証アプリのコードまで確認したセッション（aal2）だけが管理者になる。
--    アプリの画面を通らず、API を直接呼ばれても同じく弾かれる。
create or replace function public.is_staff()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
     and exists (select 1 from public.staff where user_id = auth.uid());
$$;

-- 2. お知らせ画像の置き場に、画像以外・大きすぎるファイルを置けないようにする。
--    万一管理者のアカウントが使われても、偽のページ（HTML）などを公開の置き場に置かせない。
update storage.buckets
set file_size_limit = 4 * 1024 * 1024,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'news-images';


-- ── 20261019_staff_roles.sql ──────────────────────────────────────────
-- スタッフのロール（管理者／編集者）
--
-- 管理者 (admin) : すべての操作に加えて、スタッフの招待・ロール変更・削除ができる
-- 編集者 (editor): お知らせ・スケジュール・大会・指導者・選手・お問い合わせの操作だけ
--
-- 内容の読み書き（is_staff）は今までどおり両方に許す。スタッフの管理だけを管理者に限る。
alter table public.staff
  add column role text not null default 'editor'
    check (role in ('admin', 'editor'));

-- ロールを入れる前は全員がすべての操作をできたので、今いるスタッフは管理者にしておく
update public.staff set role = 'admin';

-- 管理者か（二段階認証まで済ませたセッションに限る。is_staff と同じ考え方）
create function public.is_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
     and exists (select 1 from public.staff where user_id = auth.uid() and role = 'admin');
$$;

-- 管理者は全員の行を見て、名前・ロールを変え、削除できる。
-- 追加は招待と同時にサーバー（service_role）で行うので、authenticated には許さない。
create policy staff_select_admin on public.staff
  for select
  using (public.is_admin());

create policy staff_update_admin on public.staff
  for update
  using (public.is_admin())
  with check (public.is_admin());

create policy staff_delete_admin on public.staff
  for delete
  using (public.is_admin());

grant update (name, role), delete on table public.staff to authenticated;
grant insert, update, delete on table public.staff to service_role;

-- 管理者が1人もいなくなる変更は断る（誰もスタッフを管理できなくなるため）。
-- ロールの変更・行の削除のほか、アカウントの削除（auth.users から連鎖して消える）でも効く。
-- 管理者の行が変わったときだけ数える（管理者のいない間も、ほかの行の削除は止めない）。
-- security definer にして、操作した人の RLS に関係なく全員の行で数える。
create function public.staff_keep_one_admin()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- 2人の管理者が同時にお互いを外すと、どちらの確認も相手が残っているように見えて
  -- 0人になりうる。確認を1つずつ順番に行わせて防ぐ（ロックは取引の終わりに外れる）
  perform pg_advisory_xact_lock(hashtext('public.staff_keep_one_admin'));
  if not exists (select 1 from public.staff where role = 'admin') then
    raise exception '管理者を0人にはできません' using errcode = 'P0001';
  end if;
  return null;
end;
$$;

create trigger staff_keep_one_admin
  after update of role or delete on public.staff
  for each row
  when (old.role = 'admin')
  execute function public.staff_keep_one_admin();


-- ── 20261022_news_kin3_sweep.sql ──────────────────────────────────────
-- お知らせ「近代３種大会でペンタスロンアカデミーが上位独占！」を追加する。
-- 画像はサイト内の固定ファイル（app/public/photos/news/）を本番の URL で指す
-- （image_url は https:// で始まる必要があるため）。
-- オーナーの指示で、この大会は大会・イベントの「過去の大会」や選手の実績には載せない。
insert into public.news (title, category, body, published_at, is_published, image_url) values
  ('近代３種大会でペンタスロンアカデミーが上位独占！', 'report',
'近畿大学で開催された、大阪府近代五種バイアスロン競技協会主催の近代３種大会において、ペンタスロンアカデミー所属の選手が1位から3位までを独占しました！

１位　蒲生 貴之　（水泳50m25秒60＋レーザーラン2分56秒）
２位　山口 稜　　（水泳50m33秒78＋レーザーラン3分06秒）
３位　西川 陽治　（水泳50m29秒38＋レーザーラン3分24秒）

日頃の練習の成果を発揮し、素晴らしい結果を収めた3選手！ おめでとう！',
   '2026-10-21T15:00:00.000Z', true, 'https://pentathlon-academy.com/photos/news/2026-kin3-shooting.jpg');


-- ── 20261023_news_kin3_sweep_body.sql ─────────────────────────────────
-- お知らせ「近代３種大会でペンタスロンアカデミーが上位独占！」の本文を直す（オーナーの指示）。
-- ・順位の行の記録（かっこ書き）を、名前の下の行に移す
-- ・日本選手権への出場予定と、結びのあいさつを最後に足す
-- 本文は空行で段落、1回の改行は段落内の改行として表示される（news-article.tsx）。
update public.news
set body = '近畿大学で開催された、大阪府近代五種バイアスロン競技協会主催の近代３種大会において、ペンタスロンアカデミー所属の選手が1位から3位までを独占しました！

１位　蒲生 貴之
（水泳50m25秒60＋レーザーラン2分56秒）

２位　山口 稜
（水泳50m33秒78＋レーザーラン3分06秒）

３位　西川 陽治
（水泳50m29秒38＋レーザーラン3分24秒）

日頃の練習の成果を発揮し、素晴らしい結果を収めた3選手！ おめでとう！

なお、蒲生貴之選手は11月28日（土）に千葉で開催される近代３種日本選手権に出場する予定です。

引き続き、ペンタスロンアカデミーをよろしくお願い致します。',
    updated_at = now()
where title = '近代３種大会でペンタスロンアカデミーが上位独占！';


-- ── 20261027_news_images_select.sql ───────────────────────────────────
-- お知らせ画像の置き場で、スタッフがファイルを「見つけられる」ようにする。
--
-- 画像を外す・差し替える・記事ごと消すときに、置き場からもファイルを消すようにした（lib/db/news-image.ts）。
-- Storage の削除は、消す対象を探す select と delete の両方の許可が要る。select の許可が無いと、
-- エラーにもならずに何も消えない。
-- 公開の置き場なので、画像の表示（公開 URL）はこの設定に関係なく誰でもできる。
create policy news_images_select on storage.objects
  for select to authenticated
  using (bucket_id = 'news-images' and public.is_staff());


-- ── 20261028_add_bulljump_r5.sql ──────────────────────────────────────
-- 大会・イベントに「ブルジャンプCUP2026 第5回 長崎県大村市ラウンド」（2026-10-18）を追加する。
-- 協会サイトの「全5大会が終了、リザルト公開」（2026-10-18）で確認した、まだ載せていなかった回。
-- 日付のみ（開始時刻は非公表）なので 00:00 JST。リンクは第2〜4回と同じ協会の記事（リザルトが載っている）。
insert into public.events (title, category, starts_at, ends_at, location, description, url, is_published) values
  ('ブルジャンプCUP2026 第5回 長崎県大村市ラウンド', 'competition', '2026-10-17T15:00:00.000Z', null, '長崎県大村市', '日本近代五種協会が主催した近代３種のシリーズ戦です。', 'https://pentathlon.jp/news/%e8%bf%91%e4%bb%a33%e7%a8%ae%e3%82%b7%e3%83%aa%e3%83%bc%e3%82%ba%e3%80%8c%e3%83%96%e3%83%ab%e3%82%b8%e3%83%a3%e3%83%b3%e3%83%97cup2026%e3%80%8d%e9%96%8b%e5%82%ac%e6%b1%ba%e5%ae%9a/', true);


-- ── 20261028_update_miyashita_bio.sql ─────────────────────────────────
-- 宮下裕策さんの経歴の書き方を直す（オーナー確認済み。site.ts の COACHES と同じ内容）。
-- 「脳神経外科専攻（令和9年度付）」→「令和9年度より脳神経外科専攻予定」
-- 置き換えなので、何度実行しても結果は同じ。
update public.coaches
  set bio = array_replace(bio, '脳神経外科専攻（令和9年度付）', '令和9年度より脳神経外科専攻予定'), updated_at = now()
  where '脳神経外科専攻（令和9年度付）' = any (bio);

-- ── 20261204_news_kin3_championship.sql ────────────────────────────
-- お知らせ「蒲生貴之選手が近代３種日本選手権で優勝しました！！」を追加する（オーナーの指示）。
-- 表記は他の記事と同じく正式表記の「近代３種」にそろえる。
-- 本文は空行で段落、1回の改行は段落内の改行として表示される（news-article.tsx）。
-- 画像はサイト内の固定ファイル（app/public/photos/news/）を本番の URL で指す
-- （image_url は https:// で始まる必要があるため）。公開日は 2026-12-04（JST 00:00）。
insert into public.news (title, category, body, published_at, is_published, image_url) values
  ('蒲生貴之選手が近代３種日本選手権で優勝しました！！', 'report',
'11月28日（土）に千葉県内のリソルの森で開催された「第13回近代３種日本選手権」において、ペンタスロンアカデミー所属の蒲生貴之選手が優勝しました！

100m自由形55秒07
レーザーラン5分20秒

日々積み重ねてきたトレーニングが、結果につながりました。

ペンタスロンアカデミーは、これからも挑戦する選手たちを全力で応援していきます！

蒲生選手は第4回SASUKE甲子園にも出場しております。
是非ご覧ください！

12月13日（日）BS-TBS 19時00分〜20時54分
SASUKE甲子園2026',
   '2026-12-03T15:00:00.000Z', true, 'https://pentathlon-academy.com/photos/news/2026-kin3-championship.jpg');

-- ── 20261205_athlete_gamo_kin3_title.sql ───────────────────────────
-- 強化選手の蒲生貴之選手の実績に「第13回近代３種日本選手権 優勝」を足す（オーナーの指示）。
-- 今ある記録（50m 自由形）より上に出すため、配列の先頭に入れる。site.ts の ATHLETES と同じ内容。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
update public.athletes
  set records = '[{"event":"第13回近代３種日本選手権","time":"優勝"}]'::jsonb || records,
      updated_at = now()
  where name = '蒲生貴之'
    and not records @> '[{"event":"第13回近代３種日本選手権"}]'::jsonb;

-- ── 20261205_athlete_gamo_sasuke.sql ───────────────────────────────
-- 強化選手の蒲生貴之選手の実績に「第3回SASUKE甲子園 ベスト4」を足す（オーナーの指示）。
-- 「第13回近代３種日本選手権 優勝」のすぐ下（2番目）に入れる。site.ts の ATHLETES と同じ内容。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
update public.athletes
  set records = jsonb_insert(records, '{1}', '{"event":"第3回SASUKE甲子園","time":"ベスト4"}'::jsonb),
      updated_at = now()
  where name = '蒲生貴之'
    and not records @> '[{"event":"第3回SASUKE甲子園"}]'::jsonb;

-- ── 20261210_coach_kato_and_shoji.sql ──────────────────────────────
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

-- ── 20261220_athletes_kin3_and_coach_titles.sql ─────────────────────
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

-- ── 20261222_athlete_gamo_swim_designation.sql ──────────────────────
-- 蒲生貴之: 近代３種S指定に加えて、水泳S指定も残す（オーナーの指示）。site.ts の ATHLETES と同じ内容。
-- 指定が複数あるときは「・」で区切る（強化選手ページでは別々のバッジで出す）。
-- 置き換えなので、何度実行しても結果は同じ。
update public.athletes
  set designation = '近代３種S指定・水泳S指定', updated_at = now()
  where name = '蒲生貴之' and designation <> '近代３種S指定・水泳S指定';

-- ── 20270102_athlete_ota.sql ─────────────────────────────────────────
-- 強化選手に太田優を近代３種S指定で追加する（オーナーの指示）。site.ts の ATHLETES と同じ内容。
-- 一般の部の優勝なので、蒲生貴之（0）と岡部安司朗（一般の部 準優勝・5）のあいだに出す。
-- すでに入っていれば何もしないので、何度実行しても結果は同じ。
insert into public.athletes (name, discipline, designation, records, sort_order, is_published)
  select '太田優', 'kin3', '近代３種S指定',
         '[{"event":"近代３種日本選手権 一般の部","time":"優勝"}]'::jsonb, 3, true
  where not exists (select 1 from public.athletes where name = '太田優');
