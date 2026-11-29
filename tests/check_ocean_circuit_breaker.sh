#!/bin/sh
set -e

M="antforest/AntForestManager.m"

echo "[1/5] Checking ocean risk-control branch truly stops the queue..."
# 风控拦截分支必须调用 oceanStopWithReason 并 return，而不是只置标志
sed -n '/isOceanCleanResp && (\[resultCode isEqualToString:@"LIMIT_EXCEEDED"\]/,/^            }/p' "$M" | grep -q "oceanStopWithReason:nil" || { echo "❌ Risk-control branch does not stop ocean queue"; exit 1; }
sed -n '/isOceanCleanResp && (\[resultCode isEqualToString:@"LIMIT_EXCEEDED"\]/,/^            }/p' "$M" | grep -q "return;" || { echo "❌ Risk-control branch does not return"; exit 1; }

echo "[2/5] Checking ocean circuit-breaker flag has no redundant count>=20 guard..."
if grep -n "oceanLimitReachedToday.*&&.*cleanedSet.count >= 20" "$M"; then echo "❌ Circuit-breaker flag still ANDed with count>=20"; exit 1; fi

echo "[3/5] Checking self-ocean clean entries respect the circuit-breaker flag..."
# cleanMyOceanThoroughly 与 cleanMyOcean 两个入口都应检查熔断标志
sed -n '/-(void)cleanMyOceanThoroughly/,/^}/p' "$M" | grep -q "oceanLimitReachedToday" || { echo "❌ cleanMyOceanThoroughly ignores circuit breaker"; exit 1; }
sed -n '/-(void)cleanMyOcean{/,/^}/p' "$M" | grep -q "oceanLimitReachedToday" || { echo "❌ cleanMyOcean ignores circuit breaker"; exit 1; }

echo "[4/5] Checking ocean friend-list entry is throttled..."
sed -n '/-(void)queryOceanFriendList {/,/^}/p' "$M" | grep -q "sLastOceanFriendListReq" || { echo "❌ queryOceanFriendList has no throttle"; exit 1; }
sed -n '/-(void)queryOceanFriendList {/,/^}/p' "$M" | grep -q "60.0" || { echo "❌ Ocean friend-list throttle window missing"; exit 1; }

echo "[5/5] Checking self-ocean burst interval widened to 1.5s..."
sed -n '/myOceanCleanCount < 8/,/^                        }/p' "$M" | grep -q "1500 \* NSEC_PER_MSEC" || { echo "❌ Self-ocean burst interval not widened"; exit 1; }

echo "✅ Ocean circuit-breaker and frequency-reduction checks passed successfully!"
