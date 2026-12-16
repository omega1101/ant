#!/bin/sh
# v5.1.94: 扩展领奖并入三态串行链，取消首页独立齐发 wave（弹窗头号放大器根治）
#   红线合规：降密度/拉长时间轴，不提额/不缩等待/不加并发/不新增后台自动跑
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
chk()  { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- v5.1.94 扩展并入三态串行链 ---"
# 1. 首页独立齐发 wave 已取消：槽位7不再整波铺开
chk "$M" 'v5.1.94: 取消首页独立齐发扩展 wave' '首页独立wave已标记取消'
chk "$M" 'runAllRegisteredModules 已移入三态串行链(见 steps5114), 首页不再整波铺开' '槽位7无整波调用'
# 2. 串行链 steps 里有扩展 step
chk "$M" 'v5.1.94: 扩展领奖并入三态串行链' '串行链已加扩展step'
chk "$M" 'steps5114 addObject:^{ [[AntForestExtModules sharedInstance] runAllRegisteredModules]; }' '扩展step由串行链驱动'
# 3. Manager 里 runAllRegisteredModules 调用点唯一（仅串行链，无首页重调用）
cnt=$(grep -Fc 'runAllRegisteredModules]' "$M" || true)
if [ "$cnt" -ne 1 ]; then echo "FAIL: runAllRegisteredModules 调用点应仅1处(串行链), 实际 $cnt"; exit 1; fi
echo "ok: runAllRegisteredModules 仅串行链1处调用"
# 4. 派发间隔拉长到4s（削瞬时峰值）
chk "$E" 'const NSTimeInterval gap5116 = 4.0;' '派发间隔1.5s->4.0s'
nochk "$E" 'const NSTimeInterval gap5116 = 1.5;' '旧1.5s间隔已移除'
# 5. 轮末汇总延迟同步拉长
chk "$E" '(int64_t)(135.0 * NSEC_PER_SEC)' '汇总延迟30s->135s'
# 6. URL 精准触发仍保留（不误删功能入口）
chk "$M" '[[AntForestExtModules sharedInstance] triggerForURL:urlStr];' 'URL精准触发保留'
# 7. 既有防护不被破坏：全局闸门读点 + 风控整轮急停 + 90s波次去重
chk "$E" 'doubleForKey:@"afHeavyBulkTs89"' '全局重型闸门读点保留'
chk "$E" 'sAfExtRiskAbort81' '风控整轮急停保留'
chk "$E" 'nowDispatch74 - sAfExtWaveLastDispatch74 < 90.0' '90s波次去重保留'
# 8. 红线：不提额/不加并发（确认没有新增并发派发或提额）
nochk "$E" 'dispatch_async(dispatch_get_global_queue' '未引入并发队列'
echo "ALL PASS: v5.1.94 扩展并入三态串行链"
