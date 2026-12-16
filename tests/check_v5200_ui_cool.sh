#!/bin/sh
# v5.2.0: 分段控件 + 风控保护冷却入口 + 硬冷却叠加 + 切号统计 断言
M="${1:-antforest/AntForestManager.m}"
P="$(dirname "$M")/../PortEntry.m"
[ -f "$P" ] || P="PortEntry.m"
pass=0; fail=0
ok(){ echo "  PASS $1"; pass=$((pass+1)); }
no(){ echo "  FAIL $1"; fail=$((fail+1)); }
chk(){ # file needle label
  if grep -Fq -- "$2" "$1" 2>/dev/null; then ok "$3"; else no "$3"; fi
}

echo "== v5.2.0 界面与硬冷却检查 =="
chk "$M" "static NSTimeInterval sForestFriendRiskCooldownUntil100" "硬冷却静态变量"
chk "$M" "static BOOL isForestFriendRestricted100(void)" "硬冷却判定函数"
chk "$M" "if (isForestFriendRestricted100()) return YES" "合并闸门(软OR硬)"
chk "$M" "- (void)triggerForestRiskCooldown100WithReason" "触发冷却方法"
chk "$M" "- (void)handleForestRiskSignal100WithReason" "分级信号方法"
chk "$M" "forestRiskCooldownStatusText100" "状态文字方法"
chk "$M" "- (void)clearForestRiskCooldownManually100" "手动解除方法"
chk "$(dirname "$M")/AntForestManager.h" "forestRiskCooldownStatusText100;" "头文件声明(PortEntry可见)"
chk "$M" "handleForestRiskSignal100WithReason:memo isExplicitRisk" "信号入口挂接"
chk "$M" "isForestFriendRestricted100()) [self recordStage" "日志去重纳入硬冷却"

echo "== PortEntry 界面 =="
chk "$P" "initWithItems:@[@\"安全\", @\"均衡\", @\"极速\"]" "分段控件三档"
chk "$P" "- (void)changeCollectSpeed100:(UISegmentedControl" "分段切换方法"
chk "$P" "setInteger:mode forKey:@\"collectSpeedMode\"" "档位持久化"
chk "$P" "settingsButtonWithTitle:@\"风控保护冷却\"" "风控保护冷却入口"
chk "$P" "- (void)handleRiskCooldownTap100" "冷却入口点击"
chk "$P" "clearForestRiskCooldownManually100" "点击里手动解除"
chk "$P" "riskCooldown100.topAnchor constraintEqualToAnchor:speedRow99.bottomAnchor" "冷却行约束(在档位之后)"
# 回归守护: riskCooldown100 必须真正 addSubview, 否则参与约束但无父视图 -> 设置面板 viewDidLoad 崩溃 -> 点设置空白
chk "$P" "addSubview:riskCooldown100" "冷却行已addSubview(修复点设置空白bug)"
chk "$P" "afBootScopedKey100(@" "切号统计启动读scoped key"
chk "$P" "afSpdDetail100.trailingAnchor constraintLessThanOrEqualToAnchor:speedSeg100.leadingAnchor" "档位说明防重叠"
chk "$P" "暂无可显示的好友" "好友选择面板空状态引导(能量雨+庄园雇佣)"

# 关键: 分段控件方法定义必须在调用前(C函数), 硬冷却判定函数定义(713)应早于 afFriendRestricted99 调用
LINE_DEF=$(grep -n "static BOOL isForestFriendRestricted100(void)" "$M" | head -1 | cut -d: -f1)
LINE_CALL=$(grep -n "if (isForestFriendRestricted100()) return YES" "$M" | head -1 | cut -d: -f1)
if [ -n "$LINE_DEF" ] && [ -n "$LINE_CALL" ] && [ "$LINE_DEF" -lt "$LINE_CALL" ]; then ok "硬冷却函数先定义后调用($LINE_DEF<$LINE_CALL)"; else no "硬冷却函数定义顺序错误"; fi

echo ""
echo "结果: PASS=$pass FAIL=$fail"
[ $fail -eq 0 ]
