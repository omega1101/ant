#!/bin/sh
# v5.1.55 静默期自定义 + 活跃期门控整合 + 日志/UI 修复 防回退自检
# 背景: v5.1.55 新增两段可自定义能量优先静默期(quietWindow1/2 Start/End),
#       并纳入 isWithinTaskActiveHours() 开头, 静默期优先于活跃期;
#       同时修复日志重复导出/早间误标/领奖刷屏/速览待办等缺陷。
set -e
root="$(dirname "$0")/.."
mgr="$root/antforest/AntForestManager.m"
hdr="$root/antforest/AntForestManager.h"
entry="$root/PortEntry.m"
ext="$root/antforest/AntForestExtModules.m"

chk() {
  if ! grep -Fq "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}

echo "[v5155/1] 静默期属性与接口..."
for sym in \
  'quietWindow1Start' 'quietWindow1End' 'quietWindow2Start' 'quietWindow2End' \
  'quietWindowsDescription' 'resetQuietWindowsToDefault'; do
  chk "头文件缺静默期接口: $sym" "$sym" "$hdr"
done

echo "[v5155/2] 静默期判定与活跃期整合..."
for sym in \
  afQuietParseHHMM555 afQuietWindowResolved555 afQuietMinuteInWindow555 \
  isEnergyPriorityQuietWindow getTaskResumeAtText555 afPkTimeOk555; do
  chk "静默期符号缺失: $sym" "$sym" "$mgr"
done
chk "静默期未接入活跃期门控开头" 'if (isEnergyPriorityQuietWindow()) return NO;' "$mgr"
if ! awk '/^static BOOL isWithinTaskActiveHours\(void\)/{f=1} f&&/isEnergyPriorityQuietWindow\(\)/{print; exit} /^}/{if(f) exit}' "$mgr" | grep -Fq 'if (isEnergyPriorityQuietWindow()) return NO;'; then
  echo "FAIL: isWithinTaskActiveHours() 开头缺少静默期优先判定"
  exit 1
fi
chk "静默期默认段1缺失" '@"00:00"' "$mgr"
chk "静默期默认段2缺失" '@"07:30"' "$mgr"
chk "静默期停用(起止相同)判定缺失" 'if (s == e) return NO;' "$mgr"
chk "静默期跨午夜判定缺失" 'return (nowMinutes >= s || nowMinutes < e);' "$mgr"
chk "静默期挂起文案未改用真实恢复时机" '静默期结束后' "$mgr"

echo "[v5155/3] 设置面板..."
chk "静默期面板接口缺失" '@interface AntForestQuietWindowPanel' "$entry"
chk "静默期面板实现缺失" '@implementation AntForestQuietWindowPanel' "$entry"
chk "设置入口行缺失" 'showQuietWindow555' "$entry"
chk "恢复默认按钮缺失" 'resetQuietDefaults555' "$entry"
chk "静默期设置日志缺失" '静默期 · %@' "$entry"

echo "[v5155/4] 日志/UI 修复..."
chk "导出双开证据区去重守卫缺失" 'if (!afExportDiag5136)' "$entry"
chk "证据区同内容合并文案缺失" '同内容共出现 %ld 次，已合并' "$entry"
chk "早间黄金时段标签拆分缺失" 'isMorningWindow555' "$mgr"
chk "定时冲刺心跳归类缺失" '定时冲刺' "$mgr"
chk "PK 榜夜间门控缺失" 'afPkTimeOk555' "$mgr"
chk "海洋启动日志去重计数缺失" 'afCleanShow555' "$mgr"
chk "海洋领奖诊断签名去重缺失" 'sAfOceanTaskDiagSig555' "$mgr"
chk "扩展领奖归类前缀兼容缺失" 'afExtMarks555' "$mgr"
chk "扩展领取假成功文案未改" '已提交领取（回包未带奖励信息）' "$ext"
chk "日志面板标题未统一为收取日志" '收取日志' "$entry"

echo "✅ v5.1.55 quiet-window + log/UI regression checks passed!"
