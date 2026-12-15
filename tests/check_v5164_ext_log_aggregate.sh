#!/bin/sh
# v5.1.64: 简洁日志同类别自动聚合（扩展领奖/农场/庄园/海洋/PK榜等大量刷屏收敛为单行）
set -u
manager_file="${1:-antforest/AntForestManager.m}"
port_file="${2:-PortEntry.m}"
pass=0
fail=0
for f in "$manager_file" "$port_file"; do
    if [ ! -f "$f" ]; then
        echo "❌ source file not found: $f"
        exit 1
    fi
done
chk() {
    desc="$1"
    needle="$2"
    file="$3"
    if grep -Fq -- "$needle" "$file"; then
        echo "  ✅ $desc"
        pass=$((pass + 1))
    else
        echo "  ❌ $desc"
        fail=$((fail + 1))
    fi
}
echo "[1/4] 扩展领奖原始明细降级到详细日志..."
chk "扩展领奖不再写简洁行" '[self afLogLine:stage detail:YES];' "$manager_file"
chk "仍写入扩展领奖聚合进度行" '[self afMergeExtClaimLine:afMod4851 count:n];' "$manager_file"
echo "[2/4] 简洁导出保留聚合后的 ⟳[扩展领奖]..."
chk "导出过滤放行扩展领奖聚合行" '[log rangeOfString:@"⟳[扩展领奖]"].location == NSNotFound) return NO;' "$port_file"
echo "[3/4] 同类自动聚合 helper..."
chk "聚合 key 函数存在" 'static NSString *afPlainLogAggKey64(NSString *entry)' "$port_file"
chk "聚合函数存在" 'static NSArray<NSString *> *afAggregatePlainLogs64(NSArray<NSString *> *records)' "$port_file"
chk "警告/风控不参与聚合" '[msg hasPrefix:@"⚠️"] || [msg rangeOfString:@"风控"].location != NSNotFound' "$port_file"
chk "聚合标记文案" '（同类共 %ld 条，已自动聚合）' "$port_file"
echo "[4/4] 导出与简洁面板同时启用聚合..."
chk "简洁导出走聚合" 'afAggregatePlainLogs64([logs filteredArrayUsingPredicate:predicate])' "$port_file"
chk "简洁面板走聚合" 'if (!afVerbose4818 && !afKw4818.length) return afAggregatePlainLogs64(afOut);' "$port_file"
if [ "$fail" -gt 0 ]; then
    echo "❌ v5.1.64 ext log aggregate checks failed: $fail failed / $pass passed"
    exit 1
fi
echo "✅ v5.1.64 ext log aggregate checks passed ($pass checks)!"
exit 0
