#!/bin/sh
# v5.1.76 更保守版: 在 v5.1.75 基础上把 v5.1.63 的两个放大项回退到 5.1.62 行为
#   (单步 15s->90s; 扩展波次不再纳入串行; 删节流变量), 其余修复全部保留
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
P="$ROOT/PortEntry.m"

chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- v5.1.76 回退项 (回到 5.1.62 行为) ---"
nochk "$M" 'nowS5114 - waitSince5114 < 15.0' '单步等待已回退15s(不存在)'
chk   "$M" 'nowS5114 - waitSince5114 < 90.0' '单步等待恢复90s'
nochk "$M" '15s单步放行' '15s日志文案已移除'
chk   "$M" '90s单步放行' '90s日志文案恢复'
nochk "$M" 'sAfLastExtWaveSerial63' '扩展波次节流变量已移除'
nochk "$M" 'v5.1.63: 扩展模块' '扩展波次纳入串行块已移除'

echo "--- 保留: 扩展领奖仍由首页错峰槽位7触发(功能不丢) ---"
chk "$M" '[[AntForestExtModules sharedInstance] runAllRegisteredModules];' '扩展模块主入口仍在'

echo "--- 保留: v5.1.63 非放大项修复 ---"
chk "$M" 'queryUsingCreatureInfo' '巡护动物探测仍在'
chk "$M" 'creatureBridge63' '探测桥兜底仍在'

echo "--- 保留: v5.1.64~75 全部修复 ---"
chk "$E" 'NSInteger afDayCap = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30 : kAFExtMaxPerDay;' 'v5.1.75 额度收回10'
nochk "$E" '? 48 : kAFExtMaxPerDay' 'v5.1.75 无48分支'
chk "$M" '已停止重试（进度按已完成计）' 'v5.1.69 领奖重试封顶'
chk "$M" 'afSoftRiskCooldownUntil72' 'v5.1.72 软风控降温'
chk "$M" '不再用泛化的 userBaseInfo/userEnergy' 'v5.1.71 UID修复'
nochk "$E" 'sAfExtConcurrent74' 'v5.1.74 并发闸门已由v5.1.77撤销'
chk "$E" '服务端限流降温，已停止后续连发' 'v5.1.73 限流回写全局'
chk "$E" '连续发包无奖励' 'v5.1.74 跳过无效包'
chk "$P" '已从安全备份恢复' 'v5.1.70 Keychain备份恢复'

echo "ALL PASS"
