# 文言。画面に出す文字はここだけに置く(INV-6)。
extends RefCounted

const TITLE := "KnockChain"
const SUBTITLE := "ふっとばし連鎖アクション(仮称)"
const ANIM_LABELS := {"idle": "待機", "run": "走る", "hit": "殴る"}

const HUD_ROOM := "部屋 %s"
const HUD_CHAIN := "%d 連鎖"
const POPUP := "%d 連鎖!"
const POPUP_SCORE := "+%d"
const ROOM_ERROR := "部屋を読めません(この部屋はとばします)"
const SHEET_ERROR := "assets/sprites/player.json を読めない"
