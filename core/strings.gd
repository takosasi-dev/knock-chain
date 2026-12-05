# 文言。画面に出す文字はここだけに置く(INV-6)。
extends RefCounted

const TITLE := "KnockChain"
const SUBTITLE := "ふっとばし連鎖アクション(仮称)"
const ANIM_LABELS := {"idle": "待機", "run": "走る", "hit": "殴る"}

const HUD_ROOM := "部屋 %s"
const HUD_PUZZLE := "詰め部屋"
const HUD_HITS := "残り %d 回"
const HUD_CHAIN := "%d 連鎖"
const POPUP := "%d 連鎖!"
const POPUP_SCORE := "+%d"
const TELEGRAPH := "!"
const RESULT := "評価 %s"
const RESULT_DETAIL := "最大連鎖 %d ・ 被弾 %d ・ %.1f 秒"
const FAIL := {"hp": "倒れた… 部屋の最初から", "hits": "失敗… もう一度"}
const ROOM_ERROR := "部屋を読めません(この部屋はとばします)"
const SHEET_ERROR := "assets/sprites/player.json を読めない"
