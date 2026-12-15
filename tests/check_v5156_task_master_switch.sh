#!/bin/sh
# v5.1.56 自动任务总开关 + 收能量/任务解耦 防回退自检
# 背景: 旧“自动收取”同时门控收能量与全部日常任务；v5.1.56 拆为
#   自动收取能量(enableAutoCollect，只管收能量) + 自动任务总开关(enableAutoTasks，只管日常任务调度)。
set -e
root="$(dirname "$0")/.."
mgr="$root/antforest/AntForestManager.m"
hdr="$root/antforest/AntForestManager.h"
entry="$root/PortEntry.m"

chk() {
  if ! grep -Fq -- "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}

echo "[v5156/1] 头文件双总开关字段..."
chk "enableAutoTasks 属性缺失" '@property (assign, nonatomic) BOOL enableAutoTasks;' "$hdr"
chk "ensureBackgroundPulseTimer 头文件声明缺失" '-(void)ensureBackgroundPulseTimer;' "$hdr"

echo "[v5156/2] 任务调度链改由 enableAutoTasks 门控..."
chk "串行覆盖入口未解耦" 'if (!self.enableAutoCollect && !self.enableAutoTasks) return;' "$mgr"
chk "串行覆盖能量雨未归能量域" 'if (self.enableAutoCollect && self.enableAutoRain) [steps5114 addObject:^{ [self afRunRain509:YES]; }];' "$mgr"
chk "串行覆盖步进守卫未解耦" '(!strongSelf.enableAutoCollect && !strongSelf.enableAutoTasks)' "$mgr"
chk "聚合调度总门缺失" 'if (!self.enableAutoTasks && !self.enableAutoCollect)' "$mgr"
chk "扫描后任务块未改用自动任务门" 'if (!self.enableAutoTasks) return; // v5.1.56' "$mgr"
chk "后台脉冲空闲守卫缺 enableAutoTasks" '!strongSelf.enableScheduledCollect && !strongSelf.enableAutoTasks' "$mgr"
chk "前台激活任务未加总开关门控" 'if (!afm.enableAutoTasks) return;' "$mgr"
chk "页面动作任务未加总开关门控" 'if (!self.enableAutoTasks) return;' "$mgr"

echo "[v5156/3] 设置面板与迁移..."
chk "自动收取能量标题缺失" '@"自动收取能量"' "$entry"
chk "自动任务总开关标题缺失" '@"自动任务总开关"' "$entry"
chk "toggleAutoTasks 回调缺失" '- (void)toggleAutoTasks:(UISwitch *)sender' "$entry"
chk "初始化迁移逻辑缺失" 'manager.enableAutoTasks = [defaults objectForKey:@"enableAutoTasks"]' "$entry"
chk "导出日志缺自动任务总开关字段" '自动任务总开关=%@' "$entry"
chk "首页拉起入口未包含自动任务" 'manager.enableWaterOnLaunch || manager.enableAutoCollect || manager.enableAutoTasks' "$entry"
chk "开关行高未与既有行一致" '[autoTasks.heightAnchor constraintEqualToConstant:70]' "$entry"
chk "开关右侧约束未与既有行一致" '[autoTasksSwitch.trailingAnchor constraintEqualToAnchor:autoTasks.trailingAnchor constant:-18]' "$entry"
chk "开关垂直居中约束未与既有行一致" '[autoTasksSwitch.centerYAnchor constraintEqualToAnchor:autoTasks.centerYAnchor]' "$entry"
if grep -Fq '智能扫描成熟能量并自动拾取（总开关）' "$entry"; then
  echo "FAIL: 旧“自动收取（总开关）”文案仍在"
  exit 1
fi

echo "✅ v5.1.56 task-master switch + energy/task decoupling checks passed!"
