/*
 * 白地のロゴ（assets/logo-flat.jpg）から、五角形のマーク全体を切り出したアイコンを作る。
 *
 *   public/icons/pentathlon.png   近代五種・近代３種（強化選手の指定区分・強化選手規定の見出し）
 *
 * 実行: node scripts/prepare-mark-icon.mjs   （app/ で実行）
 *
 * 単独の競技アイコン（scripts/prepare-logo-pieces.mjs）と同じく、背景は透明・256px 角。
 * 白地を透明にするとき、面の中の白い選手のシルエットまで抜けないよう、
 * 画像の外周からつながっている白だけを抜く（塗りつぶしの要領）。
 */
import sharp from "sharp";

const SRC = "assets/logo-flat.jpg";
const DEST = "public/icons/pentathlon.png";
const ICON = 256;
/** タイルに対するマークの大きさ（競技アイコンの ICON_FILL と同じ） */
const FILL = 0.96;
/** 五角形のマークを含む範囲（元画像のpx）。下の文字「PENTATHLON ACADEMY」は含めない */
const CROP = { left: 100, top: 0, width: 1054, height: 920 };
/** これより白に近い画素を「白地」とみなす（RGB の最小値） */
const WHITE = 225;
/** 白地との境のなめらかさ（白地の判定値から下へ何段階ぶんを半透明にするか） */
const SOFT = 40;

const { data, info } = await sharp(SRC)
  .extract(CROP)
  .removeAlpha()
  .raw()
  .toBuffer({ resolveWithObject: true });
const { width: W, height: H } = info;
const minAt = (i) => Math.min(data[i * 3], data[i * 3 + 1], data[i * 3 + 2]);

// 外周から、白っぽい画素だけをたどって塗りつぶす
const bg = new Uint8Array(W * H);
const queue = [];
const push = (x, y) => {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = y * W + x;
  if (bg[i] || minAt(i) < WHITE - SOFT) return;
  bg[i] = 1;
  queue.push(i);
};
for (let x = 0; x < W; x++) {
  push(x, 0);
  push(x, H - 1);
}
for (let y = 0; y < H; y++) {
  push(0, y);
  push(W - 1, y);
}
while (queue.length) {
  const i = queue.pop();
  const x = i % W;
  const y = (i - x) / W;
  push(x + 1, y);
  push(x - 1, y);
  push(x, y + 1);
  push(x, y - 1);
}

// 塗りつぶした範囲だけ、白さに応じて透明にする
const rgba = Buffer.alloc(W * H * 4);
let minX = W, minY = H, maxX = 0, maxY = 0;
for (let i = 0; i < W * H; i++) {
  rgba[i * 4] = data[i * 3];
  rgba[i * 4 + 1] = data[i * 3 + 1];
  rgba[i * 4 + 2] = data[i * 3 + 2];
  let a = 255;
  if (bg[i]) a = Math.round(255 * Math.min(1, Math.max(0, (WHITE - minAt(i)) / SOFT)));
  rgba[i * 4 + 3] = a;
  if (a > 128) {
    const x = i % W;
    const y = (i - x) / W;
    minX = Math.min(minX, x);
    maxX = Math.max(maxX, x);
    minY = Math.min(minY, y);
    maxY = Math.max(maxY, y);
  }
}

// マークの外接矩形で切り、正方形のタイルの中央に置く
const size = Math.round(Math.max(maxX - minX + 1, maxY - minY + 1) / FILL);
const mark = await sharp(rgba, { raw: { width: W, height: H, channels: 4 } })
  .extract({ left: minX, top: minY, width: maxX - minX + 1, height: maxY - minY + 1 })
  .png()
  .toBuffer();
// sharp は1回の処理で resize を composite より先に行うので、2回に分ける
const tile = await sharp({
  create: { width: size, height: size, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
})
  .composite([
    {
      input: mark,
      left: Math.round((size - (maxX - minX + 1)) / 2),
      top: Math.round((size - (maxY - minY + 1)) / 2),
    },
  ])
  .png()
  .toBuffer();
await sharp(tile)
  .resize(ICON, ICON)
  .png({ compressionLevel: 9 })
  .toFile(DEST);

console.log(`${DEST} を書き出しました（マーク ${maxX - minX + 1}x${maxY - minY + 1}px）`);
