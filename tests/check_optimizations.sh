#!/bin/sh
set -e

M="antforest/AntForestManager.m"
H="antforest/AntForestManager.h"
PE="PortEntry.m"

echo "[1/4] Checking scan watchdog hard limit..."
grep -q "kScanRoundHardLimit = 180.0" "$M" || { echo "❌ Missing scan round hard limit constant"; exit 1; }
grep -q "sScanRoundStartedAt = now;" "$M" || { echo "❌ Scan round start time not set at scan begin"; exit 1; }
grep -q "overHardLimit" "$M" || { echo "❌ Watchdog missing hard-limit check"; exit 1; }
sed -n '/-(void)checkScanDeadlockWatchdog/,/^}/p' "$M" | grep -q "sScanRoundStartedAt" || { echo "❌ Watchdog does not consult round start time"; exit 1; }

echo "[2/4] Checking dedup FIFO eviction instead of whole-clear..."
grep -q "recordedCollectedBubblesOrder" "$M" || { echo "❌ Missing dedup insertion-order queue"; exit 1; }
grep -q "kRecordedBubblesCap = 1000" "$M" || { echo "❌ Missing dedup cap constant"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeObjectAtIndex:0" || { echo "❌ Overflow eviction is not FIFO"; exit 1; }
sed -n '/if (recordedCollectedBubbles.count >= kRecordedBubblesCap)/,/addObject:key];/p' "$M" | grep -q "removeAllObjects" && { echo "❌ Overflow still clears the whole dedup set"; exit 1; }

echo "[3/4] Checking stable SETTLE dedup key..."
grep -q "settleSeed" "$M" || { echo "❌ Missing stable SETTLE seed"; exit 1; }
grep -q "animalSettleSeq" "$M" || { echo "❌ Missing per-response animal settle sequence"; exit 1; }
sed -n '/settleSeed =/p' "$M" | grep -q "respId.length" || { echo "❌ SETTLE seed not based on respId"; exit 1; }

echo "[4/4] Checking background pulse timer lifecycle..."
grep -q "stopBackgroundPulseTimer" "$H" || { echo "❌ Missing stopBackgroundPulseTimer declaration"; exit 1; }
grep -q -- "-(void)stopBackgroundPulseTimer" "$M" || { echo "❌ Missing stopBackgroundPulseTimer implementation"; exit 1; }
grep -q "dispatch_source_cancel(sBackgroundPulseTimer)" "$M" || { echo "❌ Pulse timer never cancelled"; exit 1; }
sed -n '/-(void)ensureBackgroundPulseTimer/,/^}/p' "$M" | grep -q "dispatch_once(&" && { echo "❌ Pulse timer still one-shot dispatch_once"; exit 1; }
grep -q "\[manager stopBackgroundPulseTimer\]" "$PE" || { echo "❌ Toggle-off does not stop pulse timer"; exit 1; }

echo "✅ Watchdog, dedup, SETTLE key & pulse timer optimizations checks passed successfully!"
