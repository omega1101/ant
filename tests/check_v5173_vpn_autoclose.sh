#!/bin/sh
# v5.1.73 回归：VPN 弹窗扫描扩大容器+延迟重扫自动关闭；扩展模块限流写回全局软降温
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
E="$ROOT/antforest/AntForestExtModules.m"
P="$ROOT/PortEntry.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

# 1) 扩展模块限流写回全局降温
chk "$E" 'static void afExtNoteSoftRisk72(NSString *memo)' '扩展模块限流写回helper'
chk "$E" '@"操作存在异常", @"请稍后再试", @"频繁", @"系统繁忙", @"系统出错", @"开小差", @"限流降温"' '限流关键词含动作链停止文案'
chk "$E" 'if (!ok) afExtNoteSoftRisk72(memo);' '检测回包命中限流触发降温'
chk "$E" 'afExtNoteSoftRisk72(memo);' '动作结果回读命中限流触发降温'
n73=$(grep -Fc 'afExtNoteSoftRisk72(memo);' "$E")
if [ "$n73" -lt 2 ]; then echo "FAIL: 调用点少于2处"; exit 1; fi
echo "ok: 检测回包与动作结果两处均调用"
chk "$E" 'afSoftRiskLastLog72' '降温日志60s去重'

# 2) VPN 弹窗：向上找容器 + 延迟重扫 + 软降温
chk "$P" 'UIView *rootView73 = view;' '扫描root向上提升'
chk "$P" 'if (!sup73 || sup73 == rootView73.window) break;' '最多提升到window顶层容器'
chk "$P" 'sVpnNoBtnRetry73' '无按钮延迟重试计数'
chk "$P" '(int64_t)(0.8 * NSEC_PER_SEC)' '0.8s后重扫'
chk "$P" 'if (nowV + 180.0 > [vd doubleForKey:@"afSoftRiskCooldownUntil72"])' '命中VPN写软降温3分钟'
chk "$P" '按钮=[%@] 文本=%@' '保留诊断日志'

echo "ALL PASS v5173"
