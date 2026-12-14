# 文言。画面に出す文字はここだけに置く(INV-6)。
# 変えたら python tools/subset_font.py で字体を作り直す(tests/test_font.gd が「ここの全部の字が字体にある」を見る)。
extends RefCounted

const TITLE := "KnockChain"
const SUBTITLE := "ふっとばし連鎖アクション(仮称)"
const ANIM_LABELS := {"idle": "待機", "run": "走る", "hit": "殴る"}

# 部屋の中
const HUD_ROOM := "部屋 %s"
const HUD_PUZZLE := "詰め部屋"
const HUD_HITS := "残り %d 回"
const HUD_CHAIN := "%d 連鎖"
const HUD_BOSS := "%s  %d / %d"
const POPUP := "%d 連鎖!"
const POPUP_SCORE := "+%d"
const TELEGRAPH := "!"
const BOSS_DOWN := "%s を倒した!"
const FAIL := {"hp": "倒れた… 部屋の最初から", "hits": "失敗… もう一度"}
const ROOM_ERROR := "部屋を読めません。区域選択へ戻ります"
const SHEET_ERROR := "assets/sprites/player.json を読めない"
const BOSS_NAMES := {"boss_1": "ずしん親方", "boss_2": "つぶて大筒", "boss_3": "盾の殿様", "boss_4": "宙の大王"}

# タイトル
const TITLE_START := "はじめる"
const TITLE_SETTINGS := "設定"
const TITLE_QUIT := "おわる"
const MENU_HINT := "選ぶ: 上下左右(WASD・十字キー)  決定: Enter・Space・J / A ボタン  戻る: Esc・K / B ボタン"
const SAVE_BROKEN := "保存が読めなかったので、新しく始めました(古い物は save.broken.json に残しています)"

# 区域選択
const AREA_SELECT := "区域選択"
const AREA := "区域 %d"
const AREA_LOCKED := "区域 %d: 前の区域のボスを倒すと開きます"
const AREA_HINT := "部屋は好きな順に遊べます"
const ROOM_KINDS := {"battle": "戦闘", "puzzle": "詰め", "boss": "ボス"}
const ROOM_TILE := "%s\n%s\n%s"  # 部屋の番号・種類・最高の評価
const NO_GRADE := "-"
const BEST := "最高: 評価 %s ・ 最大連鎖 %d ・ %.1f 秒"
const BEST_NONE := "まだ記録がありません"
const BACK := "戻る"

# 結果
const RESULT_TITLE := "部屋 %s をぬけた"
const RESULT := "評価 %s"
const RESULT_DETAIL := "最大連鎖 %d ・ 被弾 %d ・ %.1f 秒"
const RESULT_NEW := "新記録!"
const RESULT_NEXT := "次の部屋へ"
const RESULT_RETRY := "もう一度"
const RESULT_AREAS := "区域選択へ"
const RESULT_AREA_OPEN := "次の区域が開いた!"

# 一時停止
const PAUSE := "一時停止"
const PAUSE_RESUME := "つづける"
const PAUSE_RESTART := "部屋のやり直し"
const PAUSE_SETTINGS := "設定"
const PAUSE_AREAS := "区域選択へ"
const PAUSE_WHY := {"key": "", "focus": "窓が選ばれていないので止めました", "pad": "ゲームパッドが抜けたので止めました"}

# 設定(FR-25)
const SETTINGS := "設定"
const SET_SFX := "効果音の音量: %d%%"
const SET_BGM := "曲の音量: %d%%"
const SET_SHAKE := "画面の揺れ: %s"
const SHAKE_NAMES := {"0": "なし", "half": "半分", "full": "普通"}
const SET_FLASH := "白い光: %s"
const FLASH_NAMES := ["なし", "あり"]
const SETTINGS_HINT := "左右か決定で変えます。変えるとすぐ効いて保存されます"
