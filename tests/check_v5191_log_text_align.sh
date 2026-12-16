#!/bin/sh
# v5.1.91 日志整理: 诊断乱入修复 + 文案向原版v3.3.2看齐
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-$ROOT/antforest}"
M="$SRC/AntForestManager.m"
chk()  { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 诊断乱入修复(6处绕过门控的afLogLine改走afRecordDiag) ---"
chk "$M" 'afRecordDiag:@"🔍诊断·领奖发包"' '领奖发包走门控'
chk "$M" 'afRecordDiag:@"🔍诊断·领奖回包"' '领奖回包走门控'
chk "$M" 'afRecordDiag:@"🔍诊断·海洋领奖"' '海洋领奖走门控'
chk "$M" 'afRecordDiag:@"🔍诊断·答题回包"' '答题回包走门控'
chk "$M" 'afRecordDiag:@"🔍诊断·本轮战果"' '本轮战果走门控'
chk "$M" 'afRecordDiag:@"🔍诊断·1V1领奖回包"' '1V1领奖走门控'

echo "--- 文案向原版看齐(诊断前缀统一 诊断 · ) ---"
chk "$M" 'BOOL isDiag = [tag hasPrefix:@"🔍诊断"] || [tag hasPrefix:@"诊断 ·"];' '门控兼容两种前缀'
chk "$M" 'normTag = [@"诊断 · " stringByAppendingString' '输出规范化为原版前缀'
chk "$M" '[stage hasPrefix:@"诊断 ·"] || [stage hasPrefix:@"🔍诊断"]' 'recordStage门控兼容'
chk "$M" 'recordTaskDecision(normTag, @"诊断", detail);' '执行历史用规范化tag'

echo "--- 保留增强体系(未倒退) ---"
chk "$M" 'afUpsertCategoryProgressLine' '聚合进度行保留'
chk "$M" 'afDiagModeOn' '诊断开关保留'

echo "ALL PASS v5.1.91 log text align"
