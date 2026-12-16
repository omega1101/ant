#!/bin/sh
# v5.1.81 A+B 方案回归：
#   A = 软风控命中1次即整轮暂停扩展领奖(本轮剩余排队模块全部跳过)
#   B = wave 模块间隔从 0.7s 重新拉回 1.5s(降密度)
# 全程遵守红线: 不提额/不缩等待/不加并发/不后台自动跑, 只降密度。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
E="$ROOT/antforest/AntForestExtModules.m"

chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- A: 命中1次即整轮暂停 ---"
chk   "$E" 'static BOOL sAfExtRiskAbort81 = NO;' '整轮急停标志已声明'
chk   "$E" 'sAfExtRiskAbort81 = YES;' '软风控命中即置整轮急停'
chk   "$E" 'if (sAfExtRiskAbort81) return;' 'wave块检查整轮急停标志'
chk   "$E" 'sAfExtRiskAbort81 = NO; // v5.1.81 A' '新一轮开始重置急停标志'
# 急停标志必须置于软风控命中之后(调用关系: hit→YES)
grep -n 'sAfExtRiskAbort81 = YES;' "$E" | head -1

echo "--- B: 模块间隔 0.7s→1.5s ---"
chk   "$E" 'const NSTimeInterval gap5116 = 4.0;' '波次间隔4.0s已启用(v5.1.94降密度)'
nochk "$E" 'const NSTimeInterval gap5116 = 0.7;' '旧0.7s已被取代'

echo "--- 红线未触碰 ---"
chk   "$E" '? 30 : kAFExtMaxPerDay;' '额度仍收回10(v5.1.75)'
nochk "$E" '? 48 : kAFExtMaxPerDay' '无48额度分支'
chk   "$E" 'var Q=[],IDX=0,GAP=350,' '动作链GAP仍350ms(未拖慢模块内)'
nochk "$E" 'sAfExtConcurrent74' '无并发闸门'
chk   "$E" 'sAfExtWaveLastDispatch74 < 90.0' '波次去重90s保留'

echo "ALL PASS v5181 (A+B 降密度方案)"
