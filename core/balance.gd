# 調整値。数値はここだけに置く(INV-6)。初期値は仕様書 §9.9 の目安で根拠は無い。Phase 1 で測って決め、§8.2 に書く。
# Phase 0 では刻みと 1 フレームの上限だけを使う。
extends RefCounted

const TICK_HZ := 120
const MAX_STEPS_PER_FRAME := 8
const SMOKE_SECONDS := 1.0  # --smoke でタイトルを出してから終わるまで(§9.11)
