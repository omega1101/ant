#!/bin/sh
# v5.1.57 双总开关边界加固 + 收能量/任务泄漏兜底 + 功耗/交互优化 防回退自检
# 背景: v5.1.56 拆分两个总开关后，复查发现仍有若干绕过路径：
#   - 任务入口可被响应链/海洋蹲点/扩展模块/静默奖励容器绕过 enableAutoTasks
#   - 能量雨页面注入与回包处理只认 enableAutoRain，未认 enableAutoCollect
#   - LogPanel 残留旧 toggleAutoCollect 实现（旧文案、未考虑任务总开关）
#   - 仅开任务时夜间/静默期后台脉冲仍每 5 秒唤醒主线程
set -e
root="$(dirname "$0")/.."
mgr="$root/antforest/AntForestManager.m"
entry="$root/PortEntry.m"
ext="$root/antforest/AntForestExtModules.m"

chk() {
  if ! grep -Fq -- "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}
neg() {
  if grep -Fq -- "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}

echo "[v5157/1] 任务入口统一加自动任务总开关兜底..."
cnt=$(grep -c 'v5.1.57 自动任务总开关兜底' "$mgr")
if [ "$cnt" -lt 17 ]; then
  echo "FAIL: 任务入口总开关兜底数量不足 ($cnt < 17)"
  exit 1
fi
chk "后台脉冲守卫未按活跃期门控" '!(strongSelf.enableAutoTasks && isWithinTaskActiveHours())' "$mgr"
chk "海洋蹲点清理未加任务总开关" 'if (!weakSelf || !weakSelf.enableAutoTasks || !weakSelf.enableCleanOcean) return;' "$mgr"
chk "保护地动物能量仍可由收取自己绕过总开关" '(!self.enableAutoCollect && !(self.enableAutoTasks && self.enableAutoPatrolNew))' "$mgr"
chk "保护地动物能量发包缺双门控" 'collectMonopolyCreatureEnergyWithCode' "$mgr"
chk "聚合调度未跳过任务关闭的仅收能量模式" '自动任务总开关关闭' "$mgr"
chk "聚合调度日志未区分仅收能量模式" '聚合调度：仅收能量模式，任务总开关关闭，仅拉起能量雨' "$mgr"

echo "[v5157/2] 收能量域补门控..."
chk "能量雨后端RPC未检查收能量总开关" '自动收取能量开关关闭' "$mgr"
chk "能量雨回包处理未检查收能量总开关" 'if (!self.enableAutoCollect || !self.enableAutoRain || ![raw isKindOfClass:NSDictionary.class]) return;' "$mgr"
chk "能量雨页面注入未检查收能量总开关" 'if (manager.enableAutoCollect && manager.enableAutoRain)' "$entry"
chk "静默奖励容器未检查任务总开关" 'if (!manager.enableAutoTasks || !manager.enableAutoRewardTasks) return;' "$entry"

echo "[v5157/3] 扩展模块受任务总开关门控..."
chk "triggerForURL 缺任务总开关" 'enableAutoTasks) return; // v5.1.57 自动任务总开关关闭时不触发扩展模块' "$ext"
chk "runAllRegisteredModules 缺任务总开关" 'enableAutoTasks) return; // v5.1.57 自动任务总开关关闭时不跑扩展模块' "$ext"
chk "扩展波次中途关闭未立即停发" 'enableAutoTasks) return; // v5.1.57 中途关闭总开关立即停发' "$ext"

echo "[v5157/4] 清理旧实现与开启即补跑..."
chk "任务总开关开启后未立即补跑聚合调度" 'if (manager.jsBridge) [manager launchAllEnabledTaskPullsFromForestHome];' "$entry"
neg "LogPanel 仍残留旧自动收取回调" '自动收取已%@' "$entry"
neg "LogPanel 旧停脉冲逻辑仍残留" 'if (!manager.isScanRunning) [manager stopBackgroundPulseTimer];' "$entry"
neg "脉冲守卫仍被失效的定时收取开关拖累" 'enableScheduledCollect && !strongSelf.enableAutoTasks' "$mgr"

echo "✅ v5.1.57 split-switch hardening + leak gates + power/UX checks passed!"
