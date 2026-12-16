#!/bin/sh
set -eu

source_file="$(dirname "$0")/../antforest/AntForestManager.m"
entry_file="$(dirname "$0")/../PortEntry.m"
header_file="$(dirname "$0")/../antforest/AntForestManager.h"
makefile="$(dirname "$0")/../Makefile"

echo "[1/4] Checking AntForestManager.h Manor declarations..."
grep -Fq 'enableAutoManor' "$header_file"
grep -Fq 'manorBridge' "$header_file"
grep -Fq 'manorH5Url' "$header_file"
grep -Fq 'handleManorResponse:' "$header_file"
grep -Fq 'queryManorTaskList' "$header_file"
grep -Fq 'handleManorTaskList:' "$header_file"
grep -Fq 'finishManorTask:' "$header_file"
grep -Fq 'receiveManorTaskAward:' "$header_file"
grep -Fq 'executeManorScriptOnWebView:' "$header_file"
grep -Fq 'signManorDaily' "$header_file"
grep -Fq 'answerManorClassroomQuestion' "$header_file"
grep -Fq 'runManorTasks' "$header_file"
grep -Fq 'feedManorChicken' "$header_file"
grep -Fq 'enterManorFarm' "$header_file"
grep -Fq 'collectManorChickenManure' "$header_file"

echo "[2/4] Checking AntForestManager.m Manor implementation..."
grep -Fq 'executeManorScriptOnWebView:' "$source_file"
grep -Fq 'signManorDaily' "$source_file"
grep -Fq 'executeClassroomAnswerScript' "$source_file"
grep -Fq 'answerManorClassroomQuestion' "$source_file"
grep -Fq 'executeManorTaskProcessScript' "$source_file"
grep -Fq 'runManorTasks' "$source_file"
grep -Fq 'queryManorTaskList' "$source_file"
grep -Fq 'handleManorTaskList:' "$source_file"
grep -Fq 'finishManorTask:' "$source_file"
grep -Fq 'receiveManorTaskAward:' "$source_file"
grep -Fq 'feedManorChicken' "$source_file"
grep -Fq 'enterManorFarm' "$source_file"
grep -Fq 'collectManorChickenManure' "$source_file"
grep -Fq 'handleManorResponse:' "$source_file"
grep -Fq 'subFarmVO' "$source_file"
grep -Fq 'farmTaskList' "$source_file"
grep -Fq 'signList' "$source_file"
grep -Fq 'ANTFARM_FOOD_TASK' "$source_file"
grep -Fq 'QA_DB' "$source_file"
grep -Fq 'com.alipay.antfarm.feedAnimal' "$source_file"
grep -Fq 'com.alipay.antfarm.enterFarm' "$source_file"
grep -Fq 'com.alipay.antfarm.sign' "$source_file"
grep -Fq 'openManorTaskPanelOnWebView' "$source_file"
grep -Fq 'closeManorTaskPanelOnWebView' "$source_file"
grep -Fq 'isManorChickenEating' "$source_file"
grep -Fq 'com.alipay.antfarm.collectManurePot' "$source_file"
grep -Fq 'com.alipay.antfarm.syncAnimalStatus' "$source_file"
grep -Fq 'com.alipay.antfarm.listFarmTask' "$source_file"
grep -Fq 'com.alipay.antfarm.doFarmTask' "$source_file"
grep -Fq 'com.alipay.antfarm.receiveFarmTaskAward' "$source_file"
grep -Fq 'TRIGGER' "$source_file"
grep -Fq 'taskDelayIndex' "$source_file"
grep -Fq 'lastKnownUserId' "$source_file"

# v5.1.19: 小鸡睡觉（只睡不起/统一回包触发/20:00~次日07:59，端点取自安卓 Sesame-M）
echo "[2.5/4] Checking v5.1.19 chicken sleep (sleep-only, unified route, 20:00~next 07:59)..."
grep -Fq 'afTryChickenSleep518WithRaw' "$source_file"
grep -Fq 'com.alipay.antfarm.sleep' "$source_file"
grep -Fq 'com.alipay.antfarm.queryLoveCabin' "$source_file"
grep -Fq 'ChickFamily' "$source_file"
grep -Fq 'hm518 < 20 * 60 && hm518 >= 8 * 60' "$source_file"
grep -Fq 'afChickenSleep518_' "$source_file"
grep -Fq 'enabledForModule:@"chickensleep"' "$source_file"
if grep -q 'com.alipay.antfarm.wakeUp' "$source_file"; then
  echo "FAIL: v5.1.19 只睡不起, wakeUp 应已移除"; exit 1
fi
# v5.1.19: 浇水与其他任务并行——让位机制必须全部清除
if grep -q 'afWaterSkippedTasks' "$source_file"; then
  echo "FAIL: v5.1.19 浇水让位标志应已移除"; exit 1
fi
if grep -q '浇水让位' "$source_file"; then
  echo "FAIL: v5.1.19 浇水让位文案应已移除"; exit 1
fi
ext_file="$(dirname "$0")/../antforest/AntForestExtModules.m"
grep -Fq '"chickensleep"' "$ext_file"
grep -Fq '小鸡睡觉' "$ext_file"
grep -Fq '只睡不起' "$ext_file"
# v5.1.32: chickensleep 已改为默认开(原 v5.1.19 断言默认关已反转)
grep -Fq 'return YES; // v5.1.32: 其余(含 chickensleep)默认开启' "$ext_file"
if grep -Fq 'if ([moduleId isEqualToString:@"chickensleep"]) return NO;' "$ext_file"; then
  echo "FAIL: v5.1.32 chickensleep 仍默认关"; exit 1
fi
if grep -Fq '[m afIsWaterRunning]' "$ext_file"; then
  echo "FAIL: v5.1.19 扩展模块浇水让位应已移除"; exit 1
fi
grep -Fq '[manager afTryChickenSleep518WithRaw:' "$entry_file"

# v5.1.20 方案A: 领奖统一链——错峰槽位0 不再单独拉起领奖, 三条保留链必须都在
echo "[2.6/4] Checking v5.1.20 reward-pull handover (slot0 removed, 3 chains kept)..."
grep -Fq '领奖活力已移交 切前台入口 + 串行覆盖调度' "$source_file"
grep -Fq '[afm queryVitalityTaskListWithForce:YES];' "$source_file"
grep -Fq '[steps5114 addObject:^{ [self queryVitalityTaskListWithForce:YES]; }];' "$source_file"
grep -Fq 'claimVitalityStageAwardsIfNeeded]; }];' "$source_file"
grep -Fq '[weakSelf queryLeyuanDailyTaskList];' "$source_file"
grep -Fq '[weakSelf gtQueryGameTreasureChance];' "$source_file"
if grep -Fq 'if (weakSelf.enableAutoRewardTasks && !isSceneDoneToday(@"VITALITY"))' "$source_file"; then
  echo "FAIL: v5.1.20 错峰槽位0 领奖拉起应已移除"; exit 1
fi

echo "[2.7/4] Checking v5.1.21 ocean claim-first + manor bg watchdog..."
grep -Fq 'BOOL afClaimableFirst521 =' "$source_file"
# v5.1.44: afOcnManualWord 关键词拦截已移除(放行海洋游戏任务), 但可领优先逻辑必须保留
if grep -Fq 'if (afOcnManualWord &&' "$source_file"; then echo "❌ v5.1.44 afOcnManualWord skip still present"; exit 1; fi
grep -Fq 'BOOL canClaim = afClaimableFirst521;' "$source_file"
grep -Fq '🌊 [海洋任务·领奖]' "$source_file"
# v5.1.46: 待交互拦截已移除(对齐官方 TODO 走完成链), 改放行标记留痕
grep -Fq 'v5.1.46: 移除 afHelpCleanTask4868 拦截' "$source_file"
grep -Fq 'static NSTimeInterval sManorBg510StartTime521 = 0;' "$source_file"
grep -Fq '庄园后台RPC 看门狗: 上一轮已占位' "$source_file"
grep -Fq 'sManorBg510StartTime521 = now;' "$source_file"
grep -Fq '庄园后台RPC 收尾: 占位 %.1fs, 已释放' "$source_file"

# v5.1.22: 小鸡睡觉独立tick/门槛留痕/家庭信息缓存/回包解析 + 阅读多轮读时长
echo "[2.8/4] Checking v5.1.22 chicken-sleep tick/logs + reading multi-round..."
ext522="$(dirname "$0")/../antforest/AntForestExtModules.m"
grep -Fq 'static void afSleepSkip522(NSString *why)' "$source_file"
grep -Fq 'afSleepSkip522(@"小鸡睡觉模块未启用")' "$source_file"
grep -Fq 'afSleepSkip522(@"无JS Bridge（未进森林/庄园页）")' "$source_file"
grep -Fq 'afChickenSleepTick522' "$source_file"
grep -Fq '[self afChickenSleepTick522];' "$source_file"
grep -Fq 'afCacheChickenSleepInfo522' "$source_file"
grep -Fq 'afHandleChickenSleepResult522' "$source_file"
grep -Fq 'afLoveCanSleep522' "$source_file"
grep -Fq 'rpc_manor_sleepq518_' "$entry_file"
grep -Fq 'rpc_manor_sleepdo518_' "$entry_file"
grep -Fq 'RD.ch>=8' "$ext522"
grep -Fq "memo:'阅读:首页无bookId'" "$ext522"
if grep -q 'com.alipay.antfarm.wakeUp' "$source_file" "$entry_file"; then
  echo "FAIL: v5.1.22 只睡不起, wakeUp 不应出现"; exit 1
fi

echo "[3/4] Checking PortEntry.m UI & Hook integration..."
grep -Fq 'toggleAutoManor:' "$entry_file"
grep -Fq '蚂蚁庄园' "$entry_file"
grep -Fq '蚂蚁庄园=' "$entry_file"
grep -Fq 'enableAutoManor' "$entry_file"
grep -Fq 'manager.manorBridge = self;' "$entry_file"
grep -Fq 'checkAndRunManorAutomations' "$entry_file"
grep -Fq 'handleManorResponse:' "$entry_file"
grep -Fq 'ManorProbe-RPC-REQ' "$entry_file"

# v5.1.17: 探针修复——原生 callRPC 发包也纳入抓包（去 #if 编译禁用 + 运行时开关记录）
echo "[3.5/4] Checking v5.1.17 native RPC probe fix..."
grep -Fq 'callRPC:completeBlock:' "$entry_file"
grep -Fq '🎯[抓包·原生]' "$entry_file"
grep -Fq 'enableRPCProbe && str.length' "$entry_file"
if grep -q '^#if !ENABLE_PROBE_LOGS' "$entry_file"; then
  echo "❌ native RPC hook still compiled out" >&2
  exit 1
fi

# v5.1.32: 回退到 5.1.22 基线 + 删无纸化阅读 + 小鸡睡觉默认开
echo "[3.8/4] Checking v5.1.32 revert-base + reading removed + sleep default-on..."
ext32="$(dirname "$0")/../antforest/AntForestExtModules.m"
# 阅读彻底从模块列表移除: 列表里不得再有 reading
if grep -Fq 'return @[@"dodo", @"reading",' "$ext32"; then
  echo "FAIL: v5.1.32 reading 仍在模块列表"; exit 1
fi
grep -Fq 'v5.1.32: 应用户要求彻底删除无纸化阅读功能' "$ext32"
grep -Fq 'return @[@"antstall", @"sports",' "$ext32"   # v5.1.83: dodo 已从注册移除
# 小鸡睡觉默认开 + 迁移
if grep -Fq 'if ([moduleId isEqualToString:@"chickensleep"]) return NO;' "$ext32"; then
  echo "FAIL: v5.1.32 chickensleep 仍默认关"; exit 1
fi
grep -Fq 'return YES; // v5.1.32: 其余(含 chickensleep)默认开启' "$ext32"
grep -Fq 'afext_mig_chickensleep_5132' "$ext32"

# v5.1.33: 切号统一修复(清当日锁) + 领奖真实性(v5.1.23方式) + 版本号
echo "[3.9/4] Checking v5.1.33 multi-account daily-lock clearing + claim authenticity..."
mgr33="$(dirname "$0")/../antforest/AntForestManager.m"
ext33="$(dirname "$0")/../antforest/AntForestExtModules.m"
exh33="$(dirname "$0")/../antforest/AntForestManager.h"
# 切号清理: 白名单清当日锁 + 串行调度节流复位
grep -Fq 'v5.1.33: 切号统一修复' "$mgr33"
grep -Fq 'sAfSerialCovLastDoneAt5114 = 0;' "$mgr33"
grep -Fq '@"afp_", @"afUnfinishable_"' "$mgr33"
grep -Fq '@"afChickenSleep518_"' "$mgr33"
# 领奖真实性: okr 收紧, 不再用 Object.keys(x).length>0 兜底
if grep -Fq 'return Object.keys(x).length>0;' "$ext33"; then
  echo "FAIL: v5.1.33 okr 仍把任意非空回包当成功"; exit 1
fi
grep -Fq 'prize|award|reward|energy|amount|sendStatus|finish' "$ext33"
grep -Fq '🔎 领奖明细·' "$ext33"
grep -Fq '📋 扩展本轮：领到 %ld 项 / 未返回奖励 %ld 项' "$ext33"
grep -Fq -- '-(void)afLogLine:(NSString *)line detail:(BOOL)detail;' "$exh33"

# v5.1.34: 1V1原生领奖链 + 雇佣好友面板 + 圆形头像 + 版本号
echo "[3.10/4] Checking v5.1.34 PVP native claim + manor hire panel + avatar..."
mgr34="$(dirname "$0")/../antforest/AntForestManager.m"
exh34="$(dirname "$0")/../antforest/AntForestManager.h"
# PVP 原生领奖链（不再只依赖 JS 注入）
grep -Fq 'runBackgroundPvpRewardCheckWithForce' "$mgr34"
grep -Fq 'handlePvpRewardResponse' "$mgr34"
grep -Fq 'alipay.antforest.forest.h5.receivePvpRewards' "$mgr34"
grep -Fq 'combineMapHasPvp5134' "$mgr34"
grep -Fq '[steps5114 addObject:^{ [self runBackgroundPvpRewardCheckWithForce:YES]; }];' "$mgr34"
# 雇佣好友面板 + 按 uid 隔离
grep -Fq 'manorHireFriendIds' "$mgr34"
grep -Fq '@implementation AntForestManorHirePanel' "$entry_file"
grep -Fq 'showManorHire5134' "$entry_file"
grep -Fq 'manorHireFriendIds_' "$entry_file"
# 圆形头像 + 完整昵称（去 *** 截断）
grep -Fq 'extractAvatarURLFromDictionary' "$mgr34"
grep -Fq 'portConfigureFriendPickerCell5134' "$entry_file"
if grep -Fq 'stringByAppendingString:@"***"]' "$mgr34"; then
  echo "FAIL: v5.1.34 昵称 *** 截断仍在"; exit 1
fi

# v5.1.35: 海洋清理/答题领奖诊断日志 + 调度优化 + 版本号
echo "[3.11/4] Checking v5.1.35 ocean claim diagnostics + schedule tuning..."
mgr35="$(dirname "$0")/../antforest/AntForestManager.m"
# 诊断日志（v5.1.91: 改走 afRecordDiag 门控 + 文案向原版看齐）
grep -Fq 'afRecordDiag:@"🔍诊断·海洋领奖"' "$mgr35"
grep -Fq 'afRecordDiag:@"🔍诊断·答题回包"' "$mgr35"
grep -Fq 'afRecordDiag:@"🔍诊断·领奖回包"' "$mgr35"
grep -Fq 'afRecordDiag:@"🔍诊断·领奖发包"' "$mgr35"
# 判定逻辑未被误改（仍保留关键分支）
# v5.1.44: afOcnManualWord 已移除, 改为验证可领优先 canClaim 分支保留
if grep -Fq 'if (afOcnManualWord &&' "$mgr35"; then echo "❌ v5.1.44 afOcnManualWord skip still present"; exit 1; fi
grep -Fq 'BOOL canClaim = afClaimableFirst521;' "$mgr35"
grep -Fq 'if (canClaim) {' "$mgr35"
# 调度优化：打地鼠当天去重无视 force + PK榜门槛 180->300
grep -Fq '今日已完成(含force)' "$mgr35"
grep -Fq 'if ([self afMole510DoneToday])' "$mgr35"
grep -Fq 'afPkLaunchNow - gAfPkLastLaunchTs < 300.0) return;' "$mgr35"
if grep -Fq 'gAfPkLastLaunchTs < 180.0) return;' "$mgr35"; then
  echo "FAIL: v5.1.35 PK旧180s门槛仍在"; exit 1
fi
if grep -Fq 'afMole510DoneToday] && !force' "$mgr35"; then
  echo "FAIL: v5.1.35 打地鼠旧force绕过仍在"; exit 1
fi

# v5.1.36: 修复"复制日志"导出过滤 bug —— 详细+测试双开时放行诊断/详细行
echo "[3.12/4] Checking v5.1.36 copy-log export fix + version..."
entry36="$(dirname "$0")/../PortEntry.m"
grep -Fq 'afExportDiag5136 = afExpVerbose5136 && afExpTest5136;' "$entry36"
grep -Fq 'if (afExportDiag5136) return YES;' "$entry36"
# 串场永久过滤 + 日常干净导出分支未被误删
grep -Fq '串场永久过滤' "$entry36"
grep -Fq 'if ([log rangeOfString:@"〔详〕"].location != NSNotFound) return NO;' "$entry36"
# 注: v5.1.36 版本号会被后续 v5.1.37 覆盖, 此处不再断言 v5.1.36 版本串（改在 3.13 断言 v5.1.37）

# v5.1.37: 复制日志末尾无条件附加诊断证据区 + header 标识行
echo "[3.13/4] Checking v5.1.37 unconditional diag evidence export..."
entry37="$(dirname "$0")/../PortEntry.m"
# 构建号由 v5.1.39 起统一为 v5.1.39, 此处只断言 header 结构存在(用正则避免版本串漂移)
grep -Eq '构建=v[0-9.]+ · 诊断模式=%@ · 详略=%@' "$entry37"
grep -Fq 'NSMutableArray<NSString *> *afDiag5137 = [NSMutableArray array];' "$entry37"
grep -Fq '🔍 诊断证据区（%lu 条 · 不受开关过滤）' "$entry37"
grep -Fq 'if (afExportDiag5136) return YES;' "$entry37"
# 注: v5.1.37 版本号会被 v5.1.38 覆盖, 此处不再断言 v5.1.37 版本串

# v5.1.38: 修复"蚂蚁庄园雇佣好友"行漏 Auto Layout 约束（格式一致性）
echo "[3.14/4] Checking v5.1.38 manor-hire row layout constraints..."
entry38="$(dirname "$0")/../PortEntry.m"
grep -Fq '[manorHireBtn5134.topAnchor constraintEqualToAnchor:rainGrant.bottomAnchor constant:12]' "$entry38"
grep -Fq '[manorHireBtn5134.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16]' "$entry38"
grep -Fq '[manorHireBtn5134.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16]' "$entry38"
grep -Fq '[manorHireBtn5134.heightAnchor constraintEqualToConstant:70]' "$entry38"
grep -Fq '[loop.topAnchor constraintEqualToAnchor:manorHireBtn5134.bottomAnchor constant:12]' "$entry38"
if grep -Fq '[loop.topAnchor constraintEqualToAnchor:rainGrant.bottomAnchor constant:12]' "$entry38"; then
  echo "FAIL: v5.1.38 旧 rainGrant->loop 直链仍在"; exit 1
fi
grep -Eq '构建=v[0-9.]+ · 诊断模式=%@ · 详略=%@' "$entry38"
# 注: label/Makefile 版本号会被 v5.1.39 覆盖, 此处不再断言 v5.1.38 版本串

# v5.1.39: 修复 header 构建号漏改 —— header/label/Makefile 三处版本号必须一致
#   注: 版本号会被后续版本的 auto-version 覆盖, 此处只断言结构正则一致, 具体版本一致性由生成器自检保证
echo "[3.15/4] Checking header build number + label + Makefile version structure..."
entry39="$(dirname "$0")/../PortEntry.m"
mk39="$(dirname "$0")/../Makefile"
grep -Eq '构建=v[0-9.]+ · 诊断模式=%@ · 详略=%@' "$entry39"
grep -Eq 'versionLabel.text = @"当前版本：v[0-9.]+ 正式版";' "$entry39"
grep -Eq 'VERSION := v[0-9.]+' "$mk39"

# v5.1.40: 恢复"每天留1次手动" + 计数口径澄清
echo "[3.16/4] Checking v5.1.40 auto-clean-limit 19 / server hard limit 20 / count label..."
mgr40="$(dirname "$0")/../antforest/AntForestManager.m"
grep -Fq 'static const NSInteger kOceanAutoCleanLimit = 19;' "$mgr40"
grep -Fq 'static const NSInteger kOceanServerHardLimit = 20;' "$mgr40"
if grep -Fq 'static const NSInteger kOceanAutoCleanLimit = 20;' "$mgr40"; then
  echo "FAIL: v5.1.40 自动上限仍是20(未恢复留1次手动)"; exit 1
fi
if grep -Fq 'afTodayCleanAll >= kOceanAutoCleanLimit' "$mgr40"; then
  echo "FAIL: v5.1.40 服务端到顶判断仍误用自动上限"; exit 1
fi
grep -Fq 'afTodayCleanAll >= kOceanServerHardLimit' "$mgr40"
grep -Fq 'afSrvProg4868 < kOceanServerHardLimit' "$mgr40"
grep -Fq '@"%@ · 自动清%ld位·系统 %@", taskHead, (long)cleaned, afSrvTxt498' "$mgr40"

# v5.1.41: 补齐 v3.3.0 两处芭芭农场功能（抽抽乐次数任务 + 农场乐园浮球任务）
echo "[3.17/4] Checking v5.1.41 orcharddrawtimes + orchardplay modules..."
ext41="$(dirname "$0")/../antforest/AntForestExtModules.m"
grep -Fq '@"orcharddrawtimes": @"com.alipay.antieptask.listTaskantorchard"' "$ext41"
grep -Fq '@"orchardplay": @"com.alipay.charitygamecenter.queryOptionalPlay"' "$ext41"
grep -Fq 'ANTORCHARD_DRAW_TIMES_TASK' "$ext41"
grep -Fq 'com.alipay.antieptask.finishTaskantorchard' "$ext41"
grep -Fq 'com.alipay.antieptask.receiveTaskAwardantorchard' "$ext41"
grep -Fq "playTypeList:['TASK_TRIGGER']" "$ext41"
grep -Fq "if ([mid isEqualToString:@\"orcharddrawtimes\"])" "$ext41"
grep -Fq "if ([mid isEqualToString:@\"orchardplay\"])" "$ext41"
# 两个新模块必须在 moduleIds 列表里(开关自动生成)
grep -Fq '@"orcharddrawtimes", @"orchardplay"];' "$ext41"

echo "[4/4] Checking dylib build outputs..."
test -n "$(ls "$(dirname "$0")/../build"/AntForestPort-*.dylib 2>/dev/null)"
test -n "$(ls "$(dirname "$0")/../build"/AntForestPort-*-iOS14.dylib 2>/dev/null)"

echo "✅ All Manor automation checks passed successfully!"
