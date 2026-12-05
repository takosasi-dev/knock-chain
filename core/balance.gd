# 調整値。数値はここだけに置く(INV-6)。§9.9 の初期値は作成者の目安で根拠は無い。Phase 1 で測って決め、§8.2 に書く。
# 「§9.9 に無い」と書いた値は Phase 1 の担当が足した物。長さは px、速さは px/秒、時間は tick(1/120 秒)。ui の演出は ms。
extends RefCounted

# --- 刻み(§9.9)
const TICK_HZ := 120
const DT := 1.0 / TICK_HZ
const MAX_STEPS_PER_FRAME := 8

# --- 画面(§9.9 に無い。部屋は 1 画面 = D-6。画面の枠の外は見えない壁として扱う = どの部屋でも連鎖が止まる)
const SCREEN_W := 1280.0
const SCREEN_H := 720.0
const BORDER := 200.0  # 画面の外に置く見えない壁の厚さ

# --- 殴る(§9.9)
const CHARGE_TICKS := [0, 18, 48, 90]  # 弱打・溜め 1・2・3 の境い目
const LAUNCH_SPEED := [260.0, 900.0, 1300.0, 1800.0]

# --- 飛び方(§9.9)
const G_FLY := 1200.0
const RESTITUTION := 0.8
const MAX_BOUNCES := 3
const STOP_SPEED := 220.0  # 面に当たった時にこれより遅ければ倒れる(空中の頂点では見ない。真上に飛ばすと頂点で 0 になるため)
const TRANSFER := 0.85
const NORMAL_MIX := 0.4
const AFTER_HIT := 0.5
const HEAVY_MIN_SPEED := 1100.0  # Phase 2(重い敵)で使う
const SUBSTEP_PX := 12.0
# 立っている敵が当てられて飛ぶ時の、上向きの最小の角度(度。§9.9 に無い)。「前」の殴りと同じ理由(床で反射の上限を使い切る)
const LAUNCH_MIN_LIFT_DEG := 12.0

# --- ヒットストップ(§9.9)
const HITSTOP_WEAK := 4
const HITSTOP_CHARGE := 8
const HITSTOP_PER_STAGE := 1  # 連鎖 1 段ごとに足す(2 段目から)
const HITSTOP_MAX := 14

# --- 敵(§9.9)
const TELEGRAPH_MIN_TICKS := 48  # Phase 2(敵の攻撃)で使う
const PLAYER_HP := 5
const BASE_SCORE := {"light": 100, "heavy": 300, "shield": 200, "bomb": 150, "floater": 120, "shooter": 200}
# 当たりの円の半径(INV-5。§9.9 に無い)。Phase 1 で作った種類だけを置く。部屋の検査はここに無い種類を落とす
const ENEMY_RADIUS := {"light": 26.0}
const MAX_ENEMIES := 20

# --- 自分の動き(§9.9 に無い。FR-1〜FR-3)
const PLAYER_W := 40.0  # 当たりの箱(足元が箱の下の真ん中)
const PLAYER_H := 96.0  # §4 の 6「背丈 96 px ほど」
const RUN_SPEED := 330.0
const CHARGE_MOVE_MUL := 0.4  # 溜めている間の歩く速さの割合(FR-3)
const G_PLAYER := 2400.0
const JUMP_SPEED := 760.0  # 押し続けた時の高さ 760^2 / (2*2400) = 約 120 px
const JUMP_CUT := 0.45  # 上がっている途中で離したら、上向きの速さをこの割合に(押す長さで高さが変わる)
const FALL_MAX := 1400.0
const DODGE_SPEED := 900.0
const DODGE_TICKS := 16  # 踏み込みの長さ = 無敵の長さ(FR-2)
const DODGE_COOLDOWN := 60  # 踏み込みが終わってから次に使えるまで
const HIT_RECOVER := 18  # 殴った後、次に溜め始められるまで

# --- 殴る向き(D-2。§9.9 に無い)。角度は水平から上向きが正(度)
# 「前」を真横にすると、床の敵が毎 tick 床に当たって数 px で反射の上限を使い切る。少しだけ上へ向ける
const AIM_DEG := {"front": 12.0, "up_front": 45.0, "up": 90.0, "down_front": -45.0, "down": -90.0}
# 殴る当たりの円(INV-5)。足元からの [前へ, 上へ, 半径]
const HIT_AREA := {
	"front": [50.0, 40.0, 46.0],
	"up_front": [44.0, 66.0, 50.0],
	"up": [0.0, 128.0, 52.0],
	"down_front": [46.0, 24.0, 50.0],
	"down": [0.0, -10.0, 48.0],
}
const WEAK_LIFT := 300.0  # 弱打で浮かせる上向きの速さ(FR-5)

# --- 扉(§9.9 に無い)
const DOOR_W := 64.0
const DOOR_H := 112.0

# --- 画面の演出(§9.9 に無い。共通 §4。ui だけが使う。時間は ms)
const SHAKE_LEVELS := {"0": 0.0, "half": 0.5, "full": 1.0}  # 設定の画面は Phase 3。今は起動引数 --shake=0|half|full
const SHAKE_HIT := 6.0  # 溜め打ちの揺れ(px)
const SHAKE_COLLIDE := 4.0  # 敵同士が当たった時
const SHAKE_CHAIN_END := 14.0  # 連鎖が終わった時(D-12: 大盛りはここ 1 か所)
const SHAKE_MS := 220
const FLASH_MS := 70  # 白く光る長さ(1 コマ強)
const DOWN_FADE_MS := 600  # 倒れて目を回してから消えるまで
const BUMP_MS := 220  # 連鎖数の字が跳ねる長さ(FR-11)
const BUMP_SCALE := 0.5
const POPUP_MS := 1400  # 連鎖の合計の大きな表示(FR-12)
const RESTART_HOLD_MS := 500  # やり直しの長押し(FR-27)
const NEXT_ROOM_MS := 900  # 扉に入ってから次の部屋へ
const SFX_VOLUME_DB := -6.0
const SFX_VOICES := 8
const CHAIN_PITCH_MAX := 12  # 連鎖の音程を上げる上限(半音)

const SMOKE_TIMEOUT_SECONDS := 60.0  # --smoke の打ち切り
