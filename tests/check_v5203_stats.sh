#!/bin/bash
# v5.2.3 今日能量统计乱序根治验证
set -u
M="antforest/AntForestManager.m"; P="PortEntry.m"
PASS=0; FAIL=0
chk(){ if [ "$2" = "1" ]; then echo "PASS $1"; PASS=$((PASS+1)); else echo "FAIL $1"; FAIL=$((FAIL+1)); fi; }
has(){ grep -Fq "$2" "$1" && echo 1 || echo 0; }

echo "=== 修复1: 切号时按新账号作用域重载统计内存属性 ==="
chk "切号重载逻辑存在" "$(has $M 'afMgr523.todayCollectedEnergy')"
chk "重载读 scoped today key" "$(has $M 'afScopedKey(@"todayCollectedEnergy")')"
chk "重载读 scoped total key" "$(has $M 'afScopedKey(@"totalCollectedEnergy")')"
chk "重载带自检日志" "$(has $M '统计重载(v5.2.3)')"
chk "重载用日期闸门判今日" "$(has $M 'isEqualToString:afToday523')"

echo "=== 修复2: 清空按钮补齐 scoped key ==="
chk "清空按钮写 scoped today" "$(has $P 'todayCollectedEnergy_%@')"
chk "清空按钮写 scoped total" "$(has $P 'totalCollectedEnergy_%@')"
chk "清空按钮清 scoped date" "$(has $P 'todayCollectedEnergyDate_%@')"
chk "清空按钮清收球计数" "$(has $P 'afp_collect_cnt_%@_%@')"
chk "清空后触发跨天检查重写Keychain" "$(has $P 'checkAndResetTodayEnergyIfNeeded];')"

echo "=== 修复3: Keychain 老daily回退加日期闸门 ==="
chk "日期闸门判断" "$(has $M '[partsOld95[0] isEqualToString:getCurrentDateString()]')"
chk "今日值>0闸门" "$(has $M '[partsOld95[1] integerValue] > 0')"
chk "清空Keychain连老daily账户一起删" "$(has $M 'qOld523 setObject:kAFStatsKeychainAccount70')"

echo "=== 修复4: 跨天清零收球计数口径统一 ==="
chk "跨天用savedDate定位昨天" "$(has $M 'afXd523 = (savedDate.length')"
chk "跨天清裸key计数" "$(has $M 'afp_collect_cnt_%@')"
chk "跨天清scoped计数" "$(has $M 'afp_collect_cnt_%@_%@')"

echo "=== 回归: 不破坏既有功能 ==="
chk "睡眠端到端验证仍在" "$(has $M 'afHandleSleepVerify527')"
chk "睡眠3次封顶仍在" "$(has $M 'afChickenSleepVerifyFail527')"
chk "睡眠去重仍去掉(无每日return短路)" "$([ "$(has $M 'if ([d522 boolForKey:k522]) return;')" = "0" ] && echo 1 || echo 0)"
chk "森林硬冷却仍在" "$(has $M 'isForestFriendRestricted100')"
chk "收能量scoped写入仍在" "$(has $M 'setInteger:self.todayCollectedEnergy forKey:afScopedKey')"

echo "=== 结果: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
