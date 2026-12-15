#!/bin/sh
# v5.1.75 定制版: 扩展模块每日额度收回 5.1.62 水平(每模块10次/天), 保留 v5.1.64~74 全部修复
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"

chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 额度收回 5.1.62 水平 ---"
chk "$E" 'NSInteger afDayCap = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30 : kAFExtMaxPerDay;' '有效模块额度收回(无48分支)'
nochk "$E" '? 48 : kAFExtMaxPerDay' '旧的48次额度分支已移除'
chk "$E" 'static NSInteger const kAFExtMaxPerDay      = 10;' '默认额度=10'

echo "--- 保留后续全部修复 (v5.1.69~74) ---"
chk "$M" '已停止重试（进度按已完成计）' 'v5.1.69 领奖重试封顶仍在'
chk "$M" 'afSoftRiskCooldownUntil72' 'v5.1.72 软风控降温仍在'
chk "$M" '不再用泛化的 userBaseInfo/userEnergy' 'v5.1.71 UID修复仍在'
nochk "$E" 'sAfExtConcurrent74' 'v5.1.74 全局并发闸门已由v5.1.77撤销'
chk "$E" '服务端限流降温，已停止后续连发' 'v5.1.73 限流回写全局仍在'
chk "$E" '连续发包无奖励' 'v5.1.74 跳过无效包仍在'
P="$ROOT/PortEntry.m"
chk "$P" '已从安全备份恢复' 'v5.1.70 Keychain备份恢复仍在' 

echo "ALL PASS"
