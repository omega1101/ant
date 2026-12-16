#!/bin/sh
# v5.1.99: 收取节奏三档 + 好友收能量保护熔断 断言
M="${1:-antforest/AntForestManager.m}"
H="$(dirname "$M")/AntForestManager.h"
P="$(dirname "$M")/../PortEntry.m"
[ -f "$P" ] || P="PortEntry.m"
ok=0; no=0
chk(){ if grep -Fq -- "$2" "$1"; then echo "  OK  $3"; ok=$((ok+1)); else echo "  FAIL $3"; no=$((no+1)); fi; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "  FAIL $3 (不应存在)"; no=$((no+1)); else echo "  OK  $3"; ok=$((ok+1)); fi; }

echo "== v5.1.99 三档调速 + 保护熔断 =="
chk "$H" "NSInteger collectSpeedMode" "h: collectSpeedMode属性"
chk "$M" "static NSInteger afSpeedMode99(void)" "档位读取函数"
chk "$M" "return (m >= 0 && m <= 2) ? m : 0" "默认安全档0"
chk "$M" "static BOOL afEarlyRush99(void)" "早间黄金期判定"
chk "$M" "c.hour == 7 && c.minute >= 0 && c.minute <= 35" "早间07:00~07:35"
chk "$M" "static BOOL afFriendRestricted99(void)" "好友受限保护(软风控等价)"
chk "$M" "afGlobalRiskCooldownUntil497" "覆盖497短时冷却"
chk "$M" "afSoftRiskCooldownUntil72" "覆盖软风控降温"
nochk "$M" "return isGlobalRiskStoppedToday() || afSoftRiskCooling72();" "无前向隐式调用"
# v5.1.100: 森林硬冷却已按原版叠加恢复(带100后缀), 旧的裸变量声明不应存在
nochk "$M" "static NSTimeInterval sForestFriendRiskCooldownUntil =" "无旧硬冷却裸变量"

echo "== 收球间隔按档位 =="
chk "$M" "0.90 + (arc4random_uniform(500) / 1000.0)" "安全档收球900~1400ms"
chk "$M" "0.55 + (arc4random_uniform(300) / 1000.0)" "均衡档收球550~850ms"
chk "$M" "0.40 + (arc4random_uniform(250) / 1000.0)" "安全档早间400~650ms"
chk "$M" "0.60 + (arc4random_uniform(500) / 1000.0)" "安全档气泡查询600~1100ms"

echo "== 发包前保护 =="
chk "$M" "if (!afIsSelf99 && afFriendRestricted99()) return;" "好友受限不发包"
chk "$M" "long long afShieldExp99 = [sShieldedFriendsExpireMs[userId] longLongValue]" "保护罩二次保险"

echo "== 面板开关 =="
chk "$P" "NSInteger afSavedSpeed99 = [defaults integerForKey:@\"collectSpeedMode\"]" "启动读回档位"
chk "$P" "changeCollectSpeed100:(UISegmentedControl" "分段控件切换方法(v5.1.100按原版还原)"
chk "$P" "settingsButtonWithTitle:@\"收取节奏档位\"" "面板入口按钮(原版文案)"
chk "$P" "setInteger:mode forKey:@\"collectSpeedMode\"" "档位持久化"
chk "$P" "speedRowButton99" "面板按钮属性"

echo "----"
echo "通过=$ok 失败=$no"
[ "$no" -eq 0 ]
