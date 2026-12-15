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
const HEAVY_MIN_SPEED := 1100.0  # 重い敵が飛ぶ下限。殴りの速さか、当てた飛び物の速さ(渡す割合を掛ける前)と比べる
const SUBSTEP_PX := 12.0
# 立っている敵が当てられて飛ぶ時の、上向きの最小の角度(度。§9.9 に無い)。「前」の殴りと同じ理由(床で反射の上限を使い切る)
const LAUNCH_MIN_LIFT_DEG := 12.0

# --- ヒットストップ(§9.9)
const HITSTOP_WEAK := 4
const HITSTOP_CHARGE := 8
const HITSTOP_PER_STAGE := 1  # 連鎖 1 段ごとに足す(2 段目から)
const HITSTOP_MAX := 14

# --- 敵(§9.9)
const TELEGRAPH_MIN_TICKS := 48  # 敵の攻撃の予兆の最短(FR-17)。下の *_WINDUP は全部これ以上(テストが見る)
const PLAYER_HP := 5
const BASE_SCORE := {"light": 100, "heavy": 300, "shield": 200, "bomb": 150, "floater": 120, "shooter": 200}
# 当たりの円の半径(INV-5。§9.9 に無い)。部屋の検査はここに無い種類を落とす
const ENEMY_RADIUS := {"light": 26.0, "heavy": 36.0, "shield": 28.0, "bomb": 24.0, "floater": 24.0, "shooter": 26.0}
const MAX_ENEMIES := 20

# --- 被弾(§9.9 に無い。FR-17・FR-18)
const HURT_INVULN := 90  # 当たった後の短い無敵(tick)
const GRADE_B_MAX_HURT := 2  # §9.8「B: 被弾 ≤ 2」

# --- 敵の動き(§9.9 に無い。§9.6 の「動き」の列)。速さは px/秒、時間は tick
const SAME_LEVEL_DY := 72.0  # 自分の体の真ん中と敵の中心の高さの差がこれ以下なら「同じ高さ」(殴る・突進の構えに入る)
# 軽い: 近づいて殴る
const LIGHT_WALK := 90.0
const LIGHT_REACH := 70.0  # 自分の足元との横の距離がこれ以下で構える
const LIGHT_WINDUP := 54  # 予兆(構え)
const LIGHT_ACTIVE := 8  # 殴りの当たりが出ている長さ
const LIGHT_REST := 72  # 殴った後の休み
const LIGHT_PUNCH := [36.0, 34.0]  # 殴りの当たりの円: 敵の中心から前へ・半径
# 重い: ゆっくり近づき、突進(突進の間は体が痛い)
const HEAVY_WALK := 45.0
const HEAVY_RANGE := 380.0  # 横の距離がこれ以下で同じ高さなら構える
const HEAVY_WINDUP := 66
const HEAVY_DASH := 520.0
const HEAVY_DASH_TICKS := 60  # 突進の長さの上限(壁・床の切れ目・ほかの敵で止まる)
const HEAVY_REST := 96
# 盾: 盾(前)を自分に向ける。自分が後ろへ回ってから向き直るまでの tick(すぐ向き直ると後ろから殴れない)
const SHIELD_TURN_TICKS := 40
# 爆発する敵: うろつく。自分が近づくと点滅して(予兆)爆発する。飛んで何かに当たると爆発する(FR-15)
const BOMB_WALK := 60.0
const BOMB_TURN_TICKS := [60, 180]  # うろつく向きを選び直すまでの tick(この間で乱数)
const BOMB_TRIGGER := 120.0  # 自分の体の真ん中との距離がこれ以下で点滅を始める
const BOMB_WINDUP := 84  # 点滅(予兆)の長さ
const EXPLODE_RADIUS := 150.0  # 爆発の半径(敵の円が少しでも入れば飛ぶ)
const EXPLODE_SPEED := 1200.0  # 爆発で外向きに飛ばす速さ(HEAVY_MIN_SPEED 以上なので重い敵も飛ぶ)
# 浮遊: 宙に浮いて漂う(重力無し。飛ばされると重力が効く)。攻撃しない
const FLOATER_DRIFT := [60.0, 12.0]  # 漂う幅(横・縦の振れ px)。中心は置いた所か、浮いて止まった所
const FLOATER_PERIOD := 360  # 横に 1 往復する tick(縦はその倍の速さ)
const FLOATER_DRAG := 0.95  # 弱打で浮いた時、1 tick ごとに残る速さの割合(重力の代わりに減って止まる)
const FLOATER_SETTLE := 40.0  # 浮いてこれより遅くなったら、その場で漂い直す
const FLOATER_RETURN := 45.0  # 漂う中心の高さを、置いた所の高さへ戻す速さ(px/秒。Phase 3 で足した)
# 撃つ: 離れて弾を撃つ。弾は殴ると消える(打ち返しは無い)
const SHOOTER_KEEP := 300.0  # 横の距離がこれより近いと離れる方へ歩く(歩けなければ撃つ)
const SHOOTER_WALK := 70.0
const SHOOTER_WINDUP := 60  # 構え(予兆)。終わった時の自分の体の真ん中へ撃つ
const SHOOTER_REST := 150
const BULLET_SPEED := 360.0
const BULLET_R := 9.0  # 弾の当たりの円の半径
const BULLET_LIFE := 600  # 弾が消えるまでの tick(壁・床・画面の枠に当たっても消える)

# --- ボス(§9.9 に無い。Phase 3 の担当の案。依頼者が後で変えられるよう、ボスの決まりはここと部屋の json に寄せる)
# 直接殴っても飛ばず、飛んできた敵が当たると 1 減る(D-8)。爆風だけでは減らない。部屋の waves から雑魚が出続ける(FR-21)。
# 動き: 自分へ歩く → 構え(予兆)→ 攻撃 → 休み、をくり返す。攻撃は pattern の順。
#   stomp(地響き): しゃがんで構え、跳んで着地。同じ床に立っている自分が横 stomp_range 以内なら痛い(跳ぶか避けるでかわす)。
#                  同じ床の雑魚は浮く(浮いた雑魚を溜め打ちで飛ばしてボスへ当てる)。
#   rush(突進): 構えてから自分の方へ突進(体が痛い)。壁・雑魚で止まる。
const BOSS := {
	"boss_1": {
		"r": 64.0,  # 当たりの円の半径
		"hp": 6,  # Phase 4 の前の決定で 8 → 6
		"walk": 50.0,  # 近づく速さ
		"walk_ticks": 150,  # 攻撃と攻撃の間に歩く長さ
		"pattern": ["stomp", "rush"],
		"stomp_windup": 90,  # 地響きの構え(予兆。TELEGRAPH_MIN_TICKS 以上。Phase 4 の前の決定で 72 → 90)
		"stomp_jump": 900.0,  # 跳ぶ速さ(落ちるのは G_PLAYER)
		"stomp_range": 400.0,
		"stomp_lift": 420.0,  # 揺れで雑魚を浮かせる上向きの速さ
		"rush_windup": 60,
		"rush_speed": 560.0,
		"rush_ticks": 100,
		"rest": 90,
		"angry_rest": 50,  # 体力が半分以下の時の休み
		"spawn_gap": 210,  # 雑魚を湧かせる間(tick)
		"min_minions": 3,  # 生きている雑魚がこれより少ないと湧かせる
		"spawn_grace": 60,  # 湧いた雑魚が動き出すまで
		"spawn_clear": 140.0,  # 自分の体の真ん中からこれより近い所には湧かせない(次の tick にまた見る)
	},
	# 区域 2〜4 のボス(Phase 4 の担当の案)。上の boss_1 に足した決まり:
	#   volley(扇撃ち): 構えてから、自分の体の真ん中へ volley_count 発を volley_spread 度ずつ開いて撃つ(弾は撃つ敵と同じ。殴ると消える)。
	#   drop(落下): 宙に浮くボス(hover)だけ。真上から落ちて(体が痛い)床で地響き → 床で low_ticks 休む → rise_speed で元の高さへ戻る。
	#   shield: 前(向いている側)から飛んできた敵は盾で受けて削れない(上から・後ろからは削れる)。向き直りは turn_ticks 遅れる。
	#   hover: 宙に浮き、自分の真上へ横に動く(歩くのではない)。
	"boss_2": {  # 区域 2: 扇撃ちと地響き。段の上から落とした雑魚も当てる
		"r": 60.0,
		"hp": 7,
		"walk": 60.0,
		"walk_ticks": 140,
		"pattern": ["volley", "stomp"],
		"volley_windup": 66,
		"volley_count": 3,
		"volley_spread": 16.0,
		"volley_speed": 330.0,
		"stomp_windup": 84,
		"stomp_jump": 950.0,
		"stomp_range": 420.0,
		"stomp_lift": 420.0,
		"rest": 90,
		"angry_rest": 50,
		"spawn_gap": 200,
		"min_minions": 3,
		"spawn_grace": 60,
		"spawn_clear": 140.0,
	},
	"boss_3": {  # 区域 3: 前に盾。後ろか上から当てる。突進と扇撃ち
		"r": 62.0,
		"hp": 6,
		"walk": 45.0,
		"walk_ticks": 160,
		"shield": true,
		"turn_ticks": 100,
		"pattern": ["rush", "volley"],
		"rush_windup": 66,
		"rush_speed": 520.0,
		"rush_ticks": 110,
		"volley_windup": 72,
		"volley_count": 5,
		"volley_spread": 12.0,
		"volley_speed": 300.0,
		"rest": 100,
		"angry_rest": 60,
		"spawn_gap": 190,
		"min_minions": 3,
		"spawn_grace": 60,
		"spawn_clear": 140.0,
	},
	"boss_4": {  # 区域 4: 宙に浮く。扇撃ちと落下。落ちて床で休む間が当てどころ(宙にいる間は上向きに飛ばして当てる)
		"r": 56.0,
		"hp": 8,
		"walk": 90.0,
		"walk_ticks": 150,
		"hover": true,
		"pattern": ["volley", "drop"],
		"volley_windup": 60,
		"volley_count": 4,
		"volley_spread": 14.0,
		"volley_speed": 340.0,
		"drop_windup": 72,
		"stomp_range": 360.0,
		"stomp_lift": 420.0,
		"low_ticks": 160,
		"rise_speed": 160.0,
		"rest": 80,
		"angry_rest": 45,
		"spawn_gap": 190,
		"min_minions": 3,
		"spawn_grace": 60,
		"spawn_clear": 140.0,
	},
}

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
const SHAKE_LEVELS := {"0": 0.0, "half": 0.5, "full": 1.0}  # 設定の画面の「なし・半分・普通」(FR-25)
const SHAKE_STOMP := 12.0  # ボスの地響き
const SHAKE_BOSS_HIT := 8.0  # 飛んだ敵がボスに当たった
const SPAWN_RING := 60.0  # 雑魚が湧いた所に出す輪の半径(px)
const RESULT_DELAY_MS := 700  # 扉に入ってから結果の画面を出すまで
const ERROR_MS := 2500  # 部屋を読めない理由を出してから区域選択へ戻るまで(INV-8)
const SMOKE_MENU_FRAMES := 3  # --smoke で画面が出てから押すまでのフレーム
const SHAKE_HIT := 6.0  # 溜め打ちの揺れ(px)
const SHAKE_COLLIDE := 4.0  # 敵同士が当たった時
const SHAKE_CHAIN_END := 14.0  # 連鎖が終わった時(D-12: 大盛りはここ 1 か所)
const SHAKE_EXPLODE := 10.0  # 爆発
const SHAKE_HURT := 8.0  # 自分が当たった
const BOOM_MS := 320  # 爆発の輪が広がって消えるまで
const FAIL_MS := 1400  # 失敗を出してから同じ部屋の最初へ
const HURT_BLINK_TICKS := 30  # 無敵の間の点滅で、薄い・普通を続ける長さ(tick)。0.5.2 で 6(1 秒に 10 回)から 30(1 秒に 2 回)へ: 光に弱い人のために 1 秒に 3 回より遅く
const HURT_BLINK_ALPHA := [0.45, 0.7]  # 無敵の間の薄い・普通の濃さ(0.5.2 で 0.35 から 0.45 へ。差を小さく)
const SHAKE_MS := 220
const FLASH_MS := 70  # 白く光る長さ(1 コマ強)
const FLASH_MIN_GAP_MS := 500  # 新しい白い光を始める間隔の下限(0.5.2。光に弱い人のために 1 秒に 2 回まで。光っている間に来た光は同じ 1 回に入れる)
const DOWN_FADE_MS := 600  # 倒れて目を回してから消えるまで
const BUMP_MS := 220  # 連鎖数の字が跳ねる長さ(FR-11)
const BUMP_SCALE := 0.5
const POPUP_MS := 1400  # 連鎖の合計の大きな表示(FR-12)
const RESTART_HOLD_MS := 500  # やり直しの長押し(FR-27)
const SFX_VOLUME_DB := -6.0
const MASTER_CEILING_DB := -1.0  # 全部の音を混ぜた後の上限(0.5.2。窓で録った音で、爆発と被弾と連鎖の音が同じフレームに重なって 0 dBFS に張り付いた)
const SFX_VOICES := 8
const BGM_VOLUME_DB := -10.0  # 曲の大きさ(曲の WAV は最大 -6 dBFS。効果音より後ろに置く。Phase 4 で足した)
const CHAIN_PITCH_MAX := 12  # 連鎖の音程を上げる上限(半音)
const SMASH_PITCH_STEP := 2  # 溜め打ちの音を段ごとに下げる(半音。溜め 1 はそのまま)
const SFX_JITTER := [0.0, 0.4, -0.3, 0.2, -0.45, 0.3]  # 鳴らすたびに順に足す音程の揺れ(半音。audio/sfx.gd の JITTER の音だけ)
# 敵とボスのシートの絵(Phase 5。ui/enemy_art.gd)
const FLY_SPIN_DEG := 540.0  # 飛んでいる敵を回す速さ(度/秒。進む向きの側へ回す)
const FLY_STREAKS := 3  # 飛んでいる敵の後ろに引く速さの線の数
const FLY_STREAK_PER_SPEED := 0.035  # 速さの線の長さ = 速さ(px/秒)× これ(下の範囲に収める)
const FLY_STREAK_LEN := [10.0, 56.0]
const DOWN_SHRINK := 0.4  # 倒れて消えるまでに縮む割合
const BOSS_HURT_MS := 320  # ボスが被弾の姿(目をつぶってのけぞる)でいる長さ。白い光の設定に関わらず出す(0.5.1)
const SOLID_LIP := 6.0  # 床・段の上の縁の太さ(px)
const BULLET_SPIN_DEG := 360.0  # 弾の絵(とげの玉)を回す速さ(度/秒。0.5.1。当たりは円のまま)
const GUARD_MARK_MS := 360  # 跳ね返した・盾で受けた時の小さな盾の印を出す長さ(0.5.1。白い光の設定に関わらず出す)

const SMOKE_TIMEOUT_SECONDS := 100.0  # --smoke の打ち切り
