#!/bin/sh
# v5.1.60: 乐园总数按 taskType 去重 + 限时福利单列；农场任务提取严格过滤噪声并按唯一任务统计
set -u
source_file="${1:-antforest/AntForestManager.m}"
if [ ! -f "$source_file" ]; then
    echo "❌ source file not found: $source_file"
    exit 1
fi
pass=0
fail=0
chk() {
    desc="$1"
    needle="$2"
    if grep -Fq -- "$needle" "$source_file"; then
        echo "  ✅ $desc"
        pass=$((pass + 1))
    else
        echo "  ❌ $desc"
        fail=$((fail + 1))
    fi
}

echo "[1/4] Checking task identity is taskType-first..."
chk "任务身份以 type: 为主键" 'return [@"type:" stringByAppendingString:type.lowercaseString];'
chk "去重记录索引并替换更完整副本" 'indexByKey[ident] = @(out.count);'

echo "[2/4] Checking leyuan welfare separation..."
chk "乐园限时福利独有任务集合" 'NSMutableSet<NSString *> *afLyPlayOnly60 = [NSMutableSet set];'
chk "福利任务单列不计入每日任务" 'if (afLyIdent60.length && [afLyPlayOnly60 containsObject:afLyIdent60]) {'
chk "乐园进度附限时福利数字" ' · 限时福利 %lu/%lu'
chk "乐园解析诊断含福利计数" '福利=%lu/%lu'
chk "乐园逐条清单诊断" '🔍诊断·乐园清单'

echo "[3/4] Checking farm extraction noise filter..."
chk "农场任务行真实性过滤 helper" 'static BOOL afLooksLikeFarmTaskRow60(id obj)'
chk "农场提取恢复官方任务条件" 'if (d[@"taskBaseInfo"] && [d[@"taskBaseInfo"] isKindOfClass:NSDictionary.class]) {' "$source_file"
chk "农场真值统计过滤噪声" 'if (!afLooksLikeFarmTaskRow60(t)) continue;'
chk "农场真值去重改用任务身份" 'NSString *ident = afTaskIdentity59(t);'
chk "农场解析按官方场景过滤非农场任务" 'if ([upperScene hasPrefix:@"ANTFOREST"] ||' "$source_file"

echo "[4/4] Checking farm raw/valid diagnostics..."
chk "农场诊断输出原始与有效数" '原始提取=%lu 有效任务=%lu 统计总数=%ld'
chk "农场探测日志带原始提取数" '共发现 %lu 个农场任务（原始提取 %lu）'

if [ "$fail" -gt 0 ]; then
    echo "❌ v5.1.60 task count checks failed: $fail failed / $pass passed"
    exit 1
fi
echo "✅ v5.1.60 leyuan/farm count truth checks passed ($pass checks)!"
exit 0
