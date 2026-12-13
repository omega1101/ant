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
# v5.1.30: 小鸡睡觉默认为开(原 v5.1.19 断言默认关已反转)
grep -Fq 'return YES; // v5.1.30: 其余(含 chickensleep)默认开启' "$ext_file"
if grep -Fq 'if ([moduleId isEqualToString:@"chickensleep"]) return NO;' "$ext_file"; then
  echo "FAIL: v5.1.30 chickensleep 仍默认关"; exit 1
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
grep -Fq 'if (afOcnManualWord && !afClaimableFirst521) {' "$source_file"
grep -Fq 'BOOL canClaim = afClaimableFirst521;' "$source_file"
grep -Fq '🌊 [海洋任务·领奖]' "$source_file"
grep -Fq '🌊 [海洋任务·待交互]' "$source_file"
grep -Fq 'static NSTimeInterval sManorBg510StartTime521 = 0;' "$source_file"
grep -Fq '庄园后台RPC 看门狗: 上一轮已占位' "$source_file"
grep -Fq 'sManorBg510StartTime521 = now;' "$source_file"
grep -Fq '庄园后台RPC 收尾: 占位 %.1fs, 已释放' "$source_file"

# v5.1.22: 小鸡睡觉独立tick/门槛留痕/家庭信息缓存/回包解析 + 阅读多轮读时长
echo "[2.8/4] Checking v5.1.22 chicken-sleep tick/logs + reading multi-round..."
ext522="$(dirname "$0")/../antforest/AntForestExtModules.m"
ext_hdr522="$(dirname "$0")/../antforest/AntForestExtModules.h"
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
grep -Fq '阅读:首页无bookId' "$ext522"

# v5.1.23: 睡觉家庭别墅优先/失败回退 + 领奖真实性(okr收紧/奖励明细/本轮汇总) + 阅读17轮预推
echo "[2.9/4] Checking v5.1.23 family-first sleep + strict claim + reading 17-round..."
grep -Fq 'BOOL family518 = (gid518.length > 0) || [space518 isEqualToString:@"ChickFamily"];' "$source_file"
grep -Fq 'BOOL familyNow523 = (gidNow523.length > 0);' "$source_file"
grep -Fq 'afSleepLastMode523' "$source_file"
grep -Fq 'afChickenSleepFallbackPersonal523' "$source_file"
grep -Fq 'afHandleSleepVerify527' "$source_file"
grep -Fq 'function pick(r)' "$ext522"
grep -Fq "got:GOT.join(" "$ext522"
grep -Fq 'got523 = jo[@"got"]' "$ext522"
grep -Fq '已领取奖励%@' "$ext522"
grep -Fq 'afExtWaveSummary523' "$ext522"
grep -Fq '📋 扩展本轮：领到 %ld 项' "$ext522"
grep -Fq 'for(var k=0;k<17;k++)' "$ext522"
grep -Fq 'GAP=400;' "$ext522"
if grep -q 'return Object.keys(x).length>0;' "$ext522"; then
  echo "FAIL: v5.1.23 okr 仍把任意非空回包当成功"; exit 1
fi
if grep -q 'com.alipay.antfarm.wakeUp' "$source_file" "$entry_file"; then
  echo "FAIL: v5.1.22 只睡不起, wakeUp 不应出现"; exit 1
fi

# v5.1.24: 睡觉桥存活校验/url与桥配对/4s回包确认(不假成功) + 阅读绑定 antbook 专属容器
echo "[2.95/4] Checking v5.1.24 sleep ack + reading own-container binding..."
grep -Fq 'static BOOL afSleepBridgeAlive524(id b) {' "$source_file"
grep -Fq 'if (!b518 || !afSleepBridgeAlive524(b518)) b518 = (PSDJsBridge *)self.manorBridge;' "$source_file"
grep -Fq 'NSString *url518 = [self effectiveUrlForBridge:b518];' "$source_file"
grep -Fq 'sSleepPending524 = [[NSDate date] timeIntervalSince1970];' "$source_file"
grep -Fq '小鸡睡觉：森林首页跨容器发包未被接收（需先进一次蚂蚁庄园）' "$source_file"
grep -Fq '小鸡睡觉：庄园页发包 4s 无回包，已放开额度待重试' "$source_file"
grep -Fq '@property (nonatomic, weak) id readingBridge;' "$header_file"
grep -Fq -- '- (void)runModule:(NSString *)mid;' "$ext_hdr522"
grep -Fq 'else if ([mid isEqualToString:@"reading"]) { bridge = m.readingBridge; url = m.readingH5Url; }' "$ext522"
grep -Fq 'if (!bridge && [mid isEqualToString:@"reading"]) {' "$ext522"
grep -Fq 'static BOOL isReadingURL(NSURL *url) {' "$entry_file"
grep -Fq 'manager.readingBridge = afRb524;' "$entry_file"
grep -Fq '[[AntForestExtModules sharedInstance] runModule:@"reading"];' "$entry_file"
if grep -Fq '小鸡睡觉🛌%@", familyNow523' "$source_file"; then
  echo "FAIL: v5.1.24 仍在发送后无条件报已睡(假成功)"; exit 1
fi

# v5.1.25: 睡觉当日锁按模式(允许个人小屋->家庭别墅升级) + gid 递归 + 回包驱动补发; 阅读取消"未绑定即return"
echo "[2.97/4] Checking v5.1.25 sleep upgrade + reading no-return..."
grep -Fq 'static NSString *afFindStr525(id o, NSString *key, NSInteger depth) {' "$source_file"
grep -Fq 'BOOL upgradeFamily525 = NO;' "$source_file"
grep -Fq 'afSleepUpgrade' "$source_file"
grep -Fq '小鸡睡觉：已在爱心小屋睡过 → 本次尝试升级到家庭别墅（今日一次）' "$source_file"
grep -Fq 'if (!upgradeFamily525 && [cd522 isEqualToString:getCurrentDateString()]' "$source_file"
grep -Fq '小鸡睡觉：无法升级家庭别墅（' "$source_file"
grep -Fq 'NSString *gid522 = afFindStr525(d522, @"groupId", 0);' "$source_file"
grep -Fq '小鸡睡觉：拿到亲密家庭 groupId，已补发家庭别墅睡眠' "$source_file"
grep -Fq 'forKey:@"afSleepModeDay525"' "$source_file"
if grep -Fq 'if ([NSUserDefaults.standardUserDefaults boolForKey:dk518]) return;' "$source_file"; then
  echo "FAIL: v5.1.25 当日锁仍在入口无条件 return"; exit 1
fi
grep -Fq 'bridge = mR525.jsBridge ?: mR525.rewardTaskBridge;' "$ext522"
grep -Fq '阅读森林：未取到读书容器，先用森林首页桥试跑' "$ext522"
grep -Fq '阅读:任务中心无任务[' "$ext522"
grep -Fq '阅读:首页无bookId[' "$ext522"
if grep -Fq '阅读森林：未绑定读书容器（请在支付宝打开一次「阅读森林」，之后自动跑）' "$ext522"; then
  echo "FAIL: v5.1.25 阅读仍被未绑定 return 挡住"; exit 1
fi
grep -Fq '[text containsString:@"bookpromo"]' "$entry_file"
grep -Fq '[text containsString:@"reader"]' "$entry_file"

# v5.1.26: 家庭 ID 改由 enterFamily/queryFamilyInfo 获取(用户"实际在家庭但日志说不在")
echo "[2.99/4] Checking v5.1.26 family-id source..."
grep -Fq 'com.alipay.antfarm.enterFamily' "$source_file"
grep -Fq 'com.alipay.antfarm.queryFamilyInfo' "$source_file"
grep -Fq 'rpc_manor_fam526_' "$source_file"
grep -Fq '(int64_t)(2.8 * NSEC_PER_SEC)' "$source_file"
grep -Fq 'afLoveGidSrc526' "$source_file"
grep -Fq 'afSleepDiag' "$source_file"
grep -Fq 'afSleepUpgrade' "$source_file"
grep -Fq 'afSleepPersonalHint' "$source_file"
grep -Fq '[afManorBgResp517 containsString:@"rpc_manor_fam526_"]' "$entry_file"
grep -Fq '[afManorBgOp517 containsString:@"enterFamily"]' "$entry_file"
grep -Fq '[afManorBgOp517 containsString:@"queryFamilyInfo"]' "$entry_file"

# v5.1.27: 睡觉端到端验证(回包成功不再等于已睡)
echo "[2.995/4] Checking v5.1.27 sleep state verification..."
grep -Fq 'static NSTimeInterval sSleepVerifyPending527 = 0;' "$source_file"
grep -Fq 'rpc_manor_sleepv527_' "$source_file"
grep -Fq 'BOOL asleep527 = (cd527.integerValue > 0) ||' "$source_file"
grep -Fq '已确认 countDown=%@' "$source_file"
grep -Fq '服务端受理但状态未生效' "$source_file"
grep -Fq 'afSleepUpgrade' "$source_file"
grep -Fq 'afSleepDiag' "$source_file"
grep -Fq 'afSleepPersonalHint' "$source_file"
grep -Fq '家庭未成功，已改发爱心小屋（待验证）' "$source_file"
grep -Fq -- '-(void)afHandleSleepVerify527:(NSDictionary *)raw;' "$header_file"
grep -Fq '[afManorBgResp517 containsString:@"rpc_manor_sleepv527_"]' "$entry_file"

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

# v5.1.28: 无纸化阅读改原生直连小程序网关（AntForest-Ran v4.2.1 / Sesame-F 协议）
echo "[3.9/4] Checking v5.1.28 native book reading..."
grep -Fq 'kAFBookHost528  = @"https://m.zhangwenwh.com/api"' "$ext522"
grep -Fq 'kAFBookAppId528 = @"2021003114652763"' "$ext522"
grep -Fq '/authorization' "$ext522"
grep -Fq '/user/updateWel' "$ext522"
grep -Fq '/user/forestPro' "$ext522"
grep -Fq '/book/chapter' "$ext522"
grep -Fq 'x-mass-tappid' "$ext522"
grep -Fq 'AFBookReadStart528(bridge, url);' "$ext522"
grep -Fq "AlipayJSBridge.call('getAuthCode'" "$ext522"
grep -Fq 'body[@"time"] = @(sec);' "$ext522"
grep -Fq '今日已满额 %ld/%ldg' "$ext522"
grep -Fq '[text containsString:@"2021003114652763"]' "$entry_file"
grep -Fq '[text containsString:@"zhangwenwh"]' "$entry_file"
if grep -Fq '阅读森林：未绑定读书容器（请在支付宝打开一次' "$ext522"; then
  echo "FAIL: v5.1.28 阅读仍依赖旧容器判定"; exit 1
fi

# v5.1.29: 阅读改 webview 直连(不依赖 PSDJsBridge) + token 复用 + 拉起小程序; 捐蛋二次核验
echo "[3.95/4] Checking v5.1.29 reading webview-direct + donate verify..."
grep -Fq '+ (void)afBookStartWithWebView:(id)webView url:(NSString *)url;' "$(dirname "$0")/../antforest/AntForestExtModules.h"
grep -Fq 'AFBookReadStartWeb529' "$ext522"
grep -Fq 'sAFBookWebView529' "$ext522"
grep -Fq '已拿到阅读页 webview' "$ext522"
grep -Fq '取 authCode 失败（已试 %ld 次）' "$ext522"
grep -Fq '复用缓存 token 直接开读' "$ext522"
grep -Fq 'alipays://platformapi/startapp?appId=%@' "$ext522"
grep -Fq '捐蛋成功·已核实 ' "$ext522"
grep -Fq '捐蛋回包ok但未核实' "$ext522"
grep -Fq 'id afWv529 = findWebViewInController(self);' "$entry_file"
grep -Fq '[AntForestExtModules afBookStartWithWebView:afWv529 url:' "$entry_file"
if grep -Fq "memo:'捐蛋成功·'+dstr" "$ext522"; then
  echo "FAIL: v5.1.29 捐蛋仍只看回包就认成功"; exit 1
fi
if [ "$(grep -Fc 'AFBookScheduled529();' "$ext522")" -lt 2 ]; then
  echo "FAIL: v5.1.29 阅读缺少容器无关早退"; exit 1
fi

# v5.1.30: 睡觉模块默认开+迁移+跳过可见; 阅读定时兜底真正接入脉冲
echo "[3.97/4] Checking v5.1.30 sleep-default-on + reading-scheduled..."
grep -Fq 'afext_mig_chickensleep_5130' "$ext522"
grep -Fq 'return YES; // v5.1.30: 其余(含 chickensleep)默认开启' "$ext522"
if grep -Fq 'if ([moduleId isEqualToString:@"chickensleep"]) return NO;' "$ext522"; then
  echo "FAIL: v5.1.30 小鸡睡觉仍默认关"; exit 1
fi
grep -Fq '🐣 小鸡睡觉：跳过（%@）' "$source_file"
# v5.1.31: 移除崩溃类方法调用(01:12 真机 SIGABRT), 断言其消失
if grep -Fq '[AntForestExtModules afBookScheduled529];' "$source_file"; then
  echo "FAIL: v5.1.31 崩溃调用未移除"; exit 1
fi
grep -Fq 'v5.1.31: 移除 v5.1.30 在此新增的' "$source_file"
grep -Fq '当前版本：v5.1.31 正式版' "$entry_file"

echo "[4/4] Checking dylib build outputs..."
test -n "$(ls "$(dirname "$0")/../build"/AntForestPort-*.dylib 2>/dev/null)"
test -n "$(ls "$(dirname "$0")/../build"/AntForestPort-*-iOS14.dylib 2>/dev/null)"

echo "✅ All Manor automation checks passed successfully!"
