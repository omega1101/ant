#!/bin/sh
set -e

M="antforest/AntForestManager.m"
H="antforest/AntForestManager.h"
PE="PortEntry.m"

echo "[1/8] Checking scan watchdog hard limit..."
grep -q "kScanRoundHardLimit = 180.0" "$M" || { echo "❌ Missing scan round hard limit constant"; exit 1; }
grep -q "sScanRoundStartedAt = now;" "$M" || { echo "❌ Scan round start time not set at scan begin"; exit 1; }
grep -q "overHardLimit" "$M" || { echo "❌ Watchdog missing hard-limit check"; exit 1; }
sed -n '/-(void)checkScanDeadlockWatchdog/,/^}/p' "$M" | grep -q "sScanRoundStartedAt" || { echo "❌ Watchdog does not consult round start time"; exit 1; }

echo "[2/8] Checking dedup FIFO eviction instead of whole-clear..."
grep -q "recordedCollectedBubblesOrder" "$M" || { echo "❌ Missing dedup insertion-order queue"; exit 1; }
grep -q "kRecordedBubblesCap = 1000" "$M" || { echo "❌ Missing dedup cap constant"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeObjectAtIndex:0" || { echo "❌ Overflow eviction is not FIFO"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeAllObjects" && { echo "❌ Overflow still clears the whole dedup set"; exit 1; }

echo "[3/8] Checking stable SETTLE dedup key..."
grep -q "settleSeed" "$M" || { echo "❌ Missing stable SETTLE seed"; exit 1; }
grep -q "animalSettleSeq" "$M" || { echo "❌ Missing per-response animal settle sequence"; exit 1; }
sed -n '/settleSeed =/p' "$M" | grep -q "respId.length" || { echo "❌ SETTLE seed not based on respId"; exit 1; }

echo "[4/8] Checking background pulse timer lifecycle..."
grep -q "stopBackgroundPulseTimer" "$H" || { echo "❌ Missing stopBackgroundPulseTimer declaration"; exit 1; }
grep -q -- "-(void)stopBackgroundPulseTimer" "$M" || { echo "❌ Missing stopBackgroundPulseTimer implementation"; exit 1; }
grep -q "dispatch_source_cancel(sBackgroundPulseTimer)" "$M" || { echo "❌ Pulse timer never cancelled"; exit 1; }
sed -n '/-(void)ensureBackgroundPulseTimer/,/^}/p' "$M" | grep -q "dispatch_once(&" && { echo "❌ Pulse timer still one-shot dispatch_once"; exit 1; }
grep -q "\[manager stopBackgroundPulseTimer\]" "$PE" || { echo "❌ Toggle-off does not stop pulse timer"; exit 1; }

echo "[5/8] Checking v5.1.42 optimizations (memguard gate / header switches / ocean const / diag key)..."
# 内存守护 gate 必须在串行链开头
sed -n '/- (void)afSerialCoverageRoutine5114 {/,/if (!isWithinTaskActiveHours/p' "$M" | grep -q "shouldSkipHeavy" || { echo "❌ v5.1.42 memguard gate missing in serial routine"; exit 1; }
# header 6 个新开关
grep -Fq "PK榜能量收取=%@" "$PE" || { echo "❌ v5.1.42 header missing PK switch"; exit 1; }
# v5.1.85: 海洋每日答题独立开关已删除(并入神奇海洋自动任务), header 同步去掉该项
grep -Fq "海洋每日答题" "$PE" && { echo "❌ v5.1.85 ocean-answer header field still present"; exit 1; }
grep -Fq "RPC抓包探针=%@" "$PE" || { echo "❌ v5.1.42 header missing RPC switch"; exit 1; }
grep -Fq "masterOn] ? @\"开\" : @\"关\"" "$PE" || { echo "❌ v5.1.42 header missing memguard switch"; exit 1; }
# 海洋硬上限用常量, 无字面量 >=20
grep -Fq "if (todayCleaned >= kOceanServerHardLimit) {" "$M" || { echo "❌ v5.1.42 ocean hardlimit const missing"; exit 1; }
grep -Fq "if (todayCleaned >= 20) {" "$M" && { echo "❌ v5.1.42 ocean hardlimit literal 20 still present"; exit 1; }
# diag 节流 key 去动态 detail
grep -Fq "NSString *dk = normTag;" "$M" || { echo "❌ diag throttle key not normalized(v5.1.91)"; exit 1; }

echo "[6/8] Checking v5.1.43 ocean game-task allow (afMultiManual removed, help-clean kept)..."
# afMultiManual 拦截必须移除(代码引用为0, 仅注释可提及)
if grep -q "BOOL afMultiManual" "$M"; then echo "❌ v5.1.43 afMultiManual declaration still present"; exit 1; fi
if grep -q "afMultiManual ||" "$M"; then echo "❌ v5.1.43 afMultiManual skip condition still present"; exit 1; fi
# 放行标记与完成链必须在
grep -Fq "v5.1.43: 放行海洋多阶段游戏任务" "$M" || { echo "❌ v5.1.43 allow marker missing"; exit 1; }
if grep -q "BOOL afHelpCleanTask4868" "$M"; then echo "❌ v5.1.46 help-clean skip not removed"; exit 1; fi
grep -Fq "if (isSafeOceanTask(taskType, taskTitle)) {" "$M" || { echo "❌ v5.1.43 isSafeOceanTask completion chain missing"; exit 1; }
grep -Fq 'submitMiniGameEnterEventsForJumpUrl:jumpUrl' "$M" || { echo "❌ v5.1.43 mini-game enter event chain missing"; exit 1; }

echo "[7/8] Checking v5.1.44 ocean game-task allow actually effective (earlier keyword skip removed)..."
# 更靠前的 afOcnManualWord / afMultiManual 关键词拦截必须都移除(代码层面)
if grep -q "BOOL afOcnManualWord" "$M"; then echo "❌ v5.1.44 afOcnManualWord still declared"; exit 1; fi
if grep -q "if (afOcnManualWord &&" "$M"; then echo "❌ v5.1.44 earlier keyword skip still present"; exit 1; fi
if grep -q "BOOL afMultiManual" "$M"; then echo "❌ v5.1.44 afMultiManual still declared"; exit 1; fi
if grep -q "afMultiManual ||" "$M"; then echo "❌ v5.1.44 afMultiManual skip still present"; exit 1; fi
# 可领优先(翻车点)必须保留
grep -Fq 'BOOL afClaimableFirst521 = [taskStatus isEqualToString:@"FINISHED"] ||' "$M" || { echo "❌ v5.1.44 claimable-first removed"; exit 1; }
grep -Fq 'BOOL canClaim = afClaimableFirst521;' "$M" || { echo "❌ v5.1.44 canClaim broken"; exit 1; }
# v5.1.46: help-clean 拦截必须已移除(对齐官方 TODO 一律走完成链)
if grep -q "BOOL afHelpCleanTask4868" "$M"; then echo "❌ v5.1.44/46 help-clean skip not removed"; exit 1; fi
grep -Fq 'silentlyPrefetchTaskUrl(jumpUrl)' "$M" || { echo "❌ v5.1.44 browse prefetch chain missing"; exit 1; }

echo "[8/8] Checking v5.1.46 ocean/game task completeness (diagnostic / help-clean / preactivate / gamecenter chain)..."
# P1 诊断扩容
grep -Fq '[_low35 containsString:@"玩一玩"]' "$M" || { echo "❌ v5.1.46 focus35 game keywords missing"; exit 1; }
grep -Fq '[taskType.lowercaseString containsString:@"game"]' "$M" || { echo "❌ v5.1.46 focus35 game-type keyword missing"; exit 1; }
# P2 清理拦截移除 + 放行标记
if grep -q "BOOL afHelpCleanTask4868" "$M"; then echo "❌ v5.1.46 help-clean skip still present"; exit 1; fi
grep -Fq 'v5.1.46: 移除 afHelpCleanTask4868 拦截' "$M" || { echo "❌ v5.1.46 help-clean removal marker missing"; exit 1; }
grep -Fq 'if (isSafeOceanTask(taskType, taskTitle)) {' "$M" || { echo "❌ v5.1.46 isSafeOceanTask chain missing"; exit 1; }
# P3 前置激活 + 版本 + 动态scene
grep -Fq 'com.alipay.gamecenteruprod.biz.rpc.queryGameComponent' "$M" || { echo "❌ v5.1.46 queryGameComponent preactivate missing"; exit 1; }
grep -Fq 'START_APP_FIRST_REQ' "$M" || { echo "❌ v5.1.46 START_APP_FIRST_REQ missing"; exit 1; }
grep -Fq 'paladinxVersion\":\"2.19.50' "$M" || { echo "❌ v5.1.46 enterGame version not upgraded"; exit 1; }
grep -Fq 'afScene5146 = afExtractUrlParam5146' "$M" || { echo "❌ v5.1.46 dynamic SCENE_ID missing"; exit 1; }
# P4 游戏中心完整链
grep -Fq 'static NSString *afExtractUrlParam5146' "$M" || { echo "❌ v5.1.46 afExtractUrlParam helper missing"; exit 1; }
grep -Fq 'static NSDictionary *afFindNestedDictForKey5146' "$M" || { echo "❌ v5.1.46 afFindNestedDict helper missing"; exit 1; }
grep -Fq -- '-(void)triggerGameCenterExtras5146ForScene:' "$M" || { echo "❌ v5.1.46 trigger method missing"; exit 1; }
grep -Fq -- '-(void)handleGameCenterExtras5146Response:' "$M" || { echo "❌ v5.1.46 handle method missing"; exit 1; }
grep -Fq 'gamecenter.completeBrowseTask' "$M" || { echo "❌ v5.1.46 completeBrowseTask missing"; exit 1; }
grep -Fq 'gamecenter.batchReceiveTaskPrize' "$M" || { echo "❌ v5.1.46 batchReceiveTaskPrize missing"; exit 1; }
grep -Fq 'floatingball.consult' "$M" || { echo "❌ v5.1.46 floatingball.consult missing"; exit 1; }
grep -Fq 'floatingball.complete' "$M" || { echo "❌ v5.1.46 floatingball.complete missing"; exit 1; }
grep -Fq 'BOOL isGameCenterExtrasResp5146' "$M" || { echo "❌ v5.1.46 response hook missing"; exit 1; }
grep -Fq '[self triggerGameCenterExtras5146ForScene:@"ANTFOREST"]' "$M" || { echo "❌ v5.1.46 leyuan trigger missing"; exit 1; }
grep -Fq 'triggerGameCenterExtras5146ForScene:' "$H" || { echo "❌ v5.1.46 header decl missing"; exit 1; }

echo "[9/9] Checking v5.1.47 scene-done gates removed (align official v3.3.1 background automation)..."
# 7 处方法内场景完成硬锁必须已移除
for scene in VITALITY DRAW MONOPOLY OCEAN AIFISH DODO FARM; do
  if grep -Fq "if (isSceneDoneToday(@\"$scene\")) return;" "$M"; then echo "❌ v5.1.47 scene-done gate still present: $scene"; exit 1; fi
done
# 错峰调度外层门控 + 海洋独立桥要求必须已移除
if grep -Fq '!isSceneDoneToday(@"OCEAN") && weakSelf.oceanBridge' "$M"; then echo "❌ v5.1.47 ocean independent-bridge gate still present"; exit 1; fi
if grep -Fq '!isSceneDoneToday(@"FARM")' "$M"; then echo "❌ v5.1.47 farm stagger gate still present"; exit 1; fi
# 农场 bridge 兜底 + 轮次上限 8 必须已就位
grep -Fq 'farmBridge ?: self.rewardTaskBridge ?: self.jsBridge' "$M" || { echo "❌ v5.1.47 farm bridge fallback missing"; exit 1; }
grep -Fq 'sVitalityAutoRefreshRounds < 8' "$M" || { echo "❌ v5.1.47 refresh rounds <8 missing"; exit 1; }
grep -Fq 'sVitalityAutoRefreshRounds = 8;' "$M" || { echo "❌ v5.1.47 refresh rounds =8 missing"; exit 1; }
grep -Fq '允许借森林首页 jsBridge 后台拉海洋任务' "$M" || { echo "❌ v5.1.47 ocean bridge借道 marker missing"; exit 1; }

echo "✅ Watchdog, dedup, SETTLE, pulse, v5.1.42/43/44/46/47 optimizations checks passed!"
