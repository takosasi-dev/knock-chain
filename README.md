# KnockChain(仮称)

敵を殴って飛ばし、飛んだ敵を別の敵に当てて連鎖で吹っ飛ばす、横から見たアクションゲーム。Windows 用。絵は Blender の台本で作る。

> **開発の状況: Phase 1(遊びの芯)。** 部屋 1-1〜1-3 を遊べます。敵は軽い敵 1 種だけで、攻撃してきません(形だけの絵)。
> 評価・敵の攻撃・詰め部屋・タイトルや設定の画面・保存はまだありません。名前は仮称です。

![Blender の台本で描いた自分の 3 つの動き(上から 殴る・待機・走る)](docs/phase0-player.png)

## 遊び方

殴ると敵が飛び、止まった時に倒れます。飛んだ敵が別の敵に当たると、その敵も飛びます(連鎖)。部屋の敵を全部倒すと扉が開き、扉に入ると次の部屋へ進みます(1-3 の次は 1-1 に戻ります)。

| 動作 | キーボード | ゲームパッド |
|---|---|---|
| 歩く | A / D | 左スティック・十字キー |
| 殴る向き(上・下) | W / S | 左スティック・十字キー |
| 跳ぶ(押す長さで高さが変わる) | Space | A |
| 殴る(押して溜め、離して打つ) | J | X |
| 避ける(短い無敵の踏み込み) | K | B |
| 部屋のやり直し(長押し) | R | Back |

- 殴るは押している長さで 弱打・溜め 1・溜め 2・溜め 3。弱打は浮かせるだけで倒しません。溜めている間は、自分の前に向きの印が出ます(色が段)。
- 殴る向きは離した時の方向入力で 5 つ: 何も押さない = 前、上+横 = 前斜め上、上 = 上、空中で下+横 = 前斜め下、空中で下 = 下。
- 起動の引数: `--shake=0|half|full`(画面の揺れ。既定は full)、`--no-flash`(白い光を切る)。例: `KnockChain.exe -- --shake=0 --no-flash`

## 動かすのに要る物

| 物 | 版 |
|---|---|
| Godot | 4.7.2(Windows の書き出しテンプレートも) |
| Blender | 4.2 LTS(絵を作り直す時だけ) |
| Python | 3.11 以上と Pillow(絵をシートにまとめる時だけ。効果音の合成は標準ライブラリだけ) |

Godot と Blender の場所は環境変数 `GODOT`・`BLENDER` で渡します(無ければ PATH の `godot`・`blender`)。どのコマンドも窓を出しません。

```
python tools/gd.py import     # 最初に 1 回(取り込み)
python tools/gd.py test       # テスト
python tools/gd.py export     # build/KnockChain.exe を作る
python tools/gd.py smoke      # 書き出した exe を窓なしで起動し、1-1〜1-3 を記録のとおり自動で遊んで SMOKE_OK を見る
python tools/gd.py devsmoke   # 書き出さずに、開発版の Godot で同じ smoke(実行時エラーを拾う)
python tools/gd.py art        # Blender で描き出し(art_out/)、シートにまとめる(assets/sprites/)
python tools/gd.py run res://tools/check_rooms.gd       # 全部屋の検査
python tools/gd.py run res://tools/bench_step.gd        # 敵 20 体が全部飛んでいる時の world.step() の時間
python tools/gd.py run res://tools/try_replay.gd 1-2 "80:R,30:RH,300:"   # 部屋に入力の列を流して起きた事を見る
python tools/gen_sfx.py       # 仮の効果音を合成(assets/sfx/)
```

## 作り

```
core/        画面に依存しないロジック(RefCounted)。world(1 部屋と step)・flight(飛び方と反射と当たり)・chain(連鎖と点)
             player(自分の動き)・room_store(部屋の読み込みと検査)・replay(入力の記録)・balance(数値)・strings(文言)
data/rooms/  部屋の json(区域ごとのフォルダ)
data/replays/ 部屋を通しで遊ぶ入力の記録(テストと --smoke が使う)
ui/          画面(main)・演出(fx: 揺れ・白い光・連鎖の表示)・シートの読み込み(sprites)・足元で立たせる絵(actor)
audio/       効果音の再生(sfx)
art_src/     Blender の台本(物ごと)と色の表(palette.py)
tools/       gd.py(入口)・art/(描き出しとシート)・gen_sfx.py・check_rooms.gd・bench_step.gd・try_replay.gd
assets/      シート(sprites/)と効果音(sfx/)
tests/       自前のテストランナー(python tools/gd.py test)
```

飛んだ敵の動きは物理エンジンを使わず、core が 1/120 秒の刻みで計算します(放物線と反射)。同じ打ち方なら同じ所へ飛ぶので、連鎖を狙えます。

絵は「台本で形と骨と動きを組む → 背景透過の連番を描き出す → 1 枚のシートとコマの表(足元の点・印)にまとめる → Godot が起動時に読む」の流れです。2 倍の大きさで描き、画面では半分に縮めて出します。

## ライセンス

MIT(LICENSE)。
