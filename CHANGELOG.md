# Changelog

この形は [Keep a Changelog](https://keepachangelog.com/ja/1.1.0/) に従います。版は [Semantic Versioning](https://semver.org/lang/ja/) です。

## [0.1.0] - 2026-12-04

### 追加

- Phase 1(遊びの芯): 部屋 1-1〜1-3 を遊べる
- 自分の動き: 走る・跳ぶ(押す長さで高さ)・避ける(短い無敵の踏み込み)・殴る(弱打と溜め 3 段)・殴る向き 5 つ
- 飛び方: core の自前の計算で放物線と壁・床・天井の反射。飛んだ敵が別の敵に当たると連鎖し、止まると倒れる
- 連鎖の数と点、ヒットストップ(連鎖の段ごとに少し長く)、画面の揺れ(0・半分・普通)と白い光(切れる)、連鎖の合計の大きな表示
- 仮の効果音 7 つ(tools/gen_sfx.py で合成)
- 部屋の json の検査、入力の記録(data/replays)、`--smoke` は 1-1〜1-3 を記録のとおり自動で遊ぶ
- テスト(AC-4〜AC-8 を含む)と、開発版の Godot で smoke を回す `gd.py devsmoke`

## [0.0.1] - 2026-12-04

### 追加

- Phase 0 の土台: Godot 4.7.2 のプロジェクト(1280×720、Compatibility)、Windows の exe の書き出しと `--smoke`、自前のテストランナー
- Blender の台本で作った自分(待機・走る・殴る)と、描き出し(render.py)・シートにまとめる(pack.py)流れ
- シートの表(JSON)から SpriteFrames を組み、足元の点で立たせる読み込み
