#!/bin/sh
set -e

M="antforest/AntForestManager.m"
H="antforest/AntForestManager.h"
PE="PortEntry.m"

echo "[1/7] Checking scan watchdog hard limit..."
grep -q "kScanRoundHardLimit = 180.0" "$M" || { echo "❌ Missing scan round hard limit constant"; exit 1; }
grep -q "sScanRoundStartedAt = now;" "$M" || { echo "❌ Scan round start time not set at scan begin"; exit 1; }
grep -q "overHardLimit" "$M" || { echo "❌ Watchdog missing hard-limit check"; exit 1; }
sed -n '/-(void)checkScanDeadlockWatchdog/,/^}/p' "$M" | grep -q "sScanRoundStartedAt" || { echo "❌ Watchdog does not consult round start time"; exit 1; }

echo "[2/7] Checking dedup FIFO eviction instead of whole-clear..."
grep -q "recordedCollectedBubblesOrder" "$M" || { echo "❌ Missing dedup insertion-order queue"; exit 1; }
grep -q "kRecordedBubblesCap = 1000" "$M" || { echo "❌ Missing dedup cap constant"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeObjectAtIndex:0" || { echo "❌ Overflow eviction is not FIFO"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeAllObjects" && { echo "❌ Overflow still clears the whole dedup set"; exit 1; }

echo "[3/7] Checking stable SETTLE dedup key..."
grep -q "settleSeed" "$M" || { echo "❌ Missing stable SETTLE seed"; exit 1; }
grep -q "animalSettleSeq" "$M" || { echo "❌ Missing per-response animal settle sequence"; exit 1; }
sed -n '/settleSeed =/p' "$M" | grep -q "respId.length" || { echo "❌ SETTLE seed not based on respId"; exit 1; }

echo "[4/7] Checking background pulse timer lifecycle..."
grep -q "stopBackgroundPulseTimer" "$H" || { echo "❌ Missing stopBackgroundPulseTimer declaration"; exit 1; }
grep -q -- "-(void)stopBackgroundPulseTimer" "$M" || { echo "❌ Missing stopBackgroundPulseTimer implementation"; exit 1; }
grep -q "dispatch_source_cancel(sBackgroundPulseTimer)" "$M" || { echo "❌ Pulse timer never cancelled"; exit 1; }
sed -n '/-(void)ensureBackgroundPulseTimer/,/^}/p' "$M" | grep -q "dispatch_once(&" && { echo "❌ Pulse timer still one-shot dispatch_once"; exit 1; }
grep -q "\[manager stopBackgroundPulseTimer\]" "$PE" || { echo "❌ Toggle-off does not stop pulse timer"; exit 1; }

echo "[5/7] Checking v5.1.42 optimizations (memguard gate / header switches / ocean const / diag key)..."
# 内存守护 gate 必须在串行链开头
sed -n '/- (void)afSerialCoverageRoutine5114 {/,/if (!isWithinTaskActiveHours/p' "$M" | grep -q "shouldSkipHeavy" || { echo "❌ v5.1.42 memguard gate missing in serial routine"; exit 1; }
# header 6 个新开关
grep -Fq "PK榜能量收取=%@" "$PE" || { echo "❌ v5.1.42 header missing PK switch"; exit 1; }
grep -Fq "海洋每日答题=%@" "$PE" || { echo "❌ v5.1.42 header missing ocean-answer switch"; exit 1; }
grep -Fq "RPC抓包探针=%@" "$PE" || { echo "❌ v5.1.42 header missing RPC switch"; exit 1; }
grep -Fq "masterOn] ? @\"开\" : @\"关\"" "$PE" || { echo "❌ v5.1.42 header missing memguard switch"; exit 1; }
# 海洋硬上限用常量, 无字面量 >=20
grep -Fq "if (todayCleaned >= kOceanServerHardLimit) {" "$M" || { echo "❌ v5.1.42 ocean hardlimit const missing"; exit 1; }
grep -Fq "if (todayCleaned >= 20) {" "$M" && { echo "❌ v5.1.42 ocean hardlimit literal 20 still present"; exit 1; }
# diag 节流 key 去动态 detail
grep -Fq "NSString *dk = tag;" "$M" || { echo "❌ v5.1.42 diag throttle key not simplified"; exit 1; }

echo "[6/7] Checking v5.1.43 ocean game-task allow (afMultiManual removed, help-clean kept)..."
# afMultiManual 拦截必须移除(代码引用为0, 仅注释可提及)
if grep -q "BOOL afMultiManual" "$M"; then echo "❌ v5.1.43 afMultiManual declaration still present"; exit 1; fi
if grep -q "afMultiManual ||" "$M"; then echo "❌ v5.1.43 afMultiManual skip condition still present"; exit 1; fi
# 放行标记与完成链必须在
grep -Fq "v5.1.43: 放行海洋多阶段游戏任务" "$M" || { echo "❌ v5.1.43 allow marker missing"; exit 1; }
grep -Fq "if (afHelpCleanTask4868) {" "$M" || { echo "❌ v5.1.43 help-clean skip removed"; exit 1; }
grep -Fq "if (isSafeOceanTask(taskType, taskTitle)) {" "$M" || { echo "❌ v5.1.43 isSafeOceanTask completion chain missing"; exit 1; }
grep -Fq 'submitMiniGameEnterEventsForJumpUrl:jumpUrl' "$M" || { echo "❌ v5.1.43 mini-game enter event chain missing"; exit 1; }

echo "[7/7] Checking v5.1.44 ocean game-task allow actually effective (earlier keyword skip removed)..."
# 更靠前的 afOcnManualWord / afMultiManual 关键词拦截必须都移除(代码层面)
if grep -q "BOOL afOcnManualWord" "$M"; then echo "❌ v5.1.44 afOcnManualWord still declared"; exit 1; fi
if grep -q "if (afOcnManualWord &&" "$M"; then echo "❌ v5.1.44 earlier keyword skip still present"; exit 1; fi
if grep -q "BOOL afMultiManual" "$M"; then echo "❌ v5.1.44 afMultiManual still declared"; exit 1; fi
if grep -q "afMultiManual ||" "$M"; then echo "❌ v5.1.44 afMultiManual skip still present"; exit 1; fi
# 可领优先(翻车点)必须保留
grep -Fq 'BOOL afClaimableFirst521 = [taskStatus isEqualToString:@"FINISHED"] ||' "$M" || { echo "❌ v5.1.44 claimable-first removed"; exit 1; }
grep -Fq 'BOOL canClaim = afClaimableFirst521;' "$M" || { echo "❌ v5.1.44 canClaim broken"; exit 1; }
# 保留 help-clean 拦截 + 完成链
grep -Fq "if (afHelpCleanTask4868) {" "$M" || { echo "❌ v5.1.44 help-clean skip removed"; exit 1; }
grep -Fq 'silentlyPrefetchTaskUrl(jumpUrl)' "$M" || { echo "❌ v5.1.44 browse prefetch chain missing"; exit 1; }

echo "✅ Watchdog, dedup, SETTLE key, pulse timer, v5.1.42/43/44 optimizations checks passed successfully!"
