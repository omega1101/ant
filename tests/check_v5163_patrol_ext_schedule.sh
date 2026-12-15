#!/bin/sh
# v5.1.63: 首页调度补齐保护地巡护探测 + 扩展模块(蚂蚁新村/摆摊/保护地)串行兜底 + 串行覆盖防饿死
set -u
manager_file="${1:-antforest/AntForestManager.m}"
ext_file="${2:-antforest/AntForestExtModules.m}"
for f in "$manager_file" "$ext_file"; do
    if [ ! -f "$f" ]; then
        echo "❌ source file not found: $f"
        exit 1
    fi
done
pass=0
fail=0
chk() {
    desc="$1"
    needle="$2"
    file="$3"
    if grep -Fq -- "$needle" "$file"; then
        echo "  ✅ $desc"
        pass=$((pass + 1))
    else
        echo "  ❌ $desc"
        fail=$((fail + 1))
    fi
}

echo "[1/5] 保护地巡护动物探测：纳入首页聚合 + 串行覆盖 + 桥兜底..."
chk "首页聚合保护地槽位带巡护探测" '[weakSelf queryUsingCreatureInfo];' "$manager_file"
chk "串行覆盖加入巡护探测步骤" 'if (self.enableAutoCollect || self.enableAutoPatrolNew) [steps5114 addObject:^{ [self queryUsingCreatureInfo]; }];' "$manager_file"
chk "探测桥支持首页/保护地兜底" 'PSDJsBridge *creatureBridge63 = self.jsBridge ?: self.monopolyBridge ?: self.rewardTaskBridge;' "$manager_file"
chk "收取桥支持首页/保护地兜底" 'PSDJsBridge *collectBridge63 = self.jsBridge ?: self.monopolyBridge ?: self.rewardTaskBridge;' "$manager_file"
chk "探测改走 safeFlushBridge" '[self safeFlushBridge:creatureBridge63 message:arg url:creatureUrl63];' "$manager_file"
chk "收取改走 safeFlushBridge" '[self safeFlushBridge:collectBridge63 message:arg url:collectUrl63];' "$manager_file"

echo "[2/5] 扩展模块纳入串行覆盖兜底（v5.1.76 更保守版已回退到 5.1.62：扩展波次不再进串行，仅首页错峰槽位7触发）..."
if grep -Fq -- 'sAfLastExtWaveSerial63' "$manager_file"; then echo "  ❌ 扩展波次节流变量应已移除"; fail=$((fail + 1)); else echo "  ✅ 扩展波次节流变量已移除"; pass=$((pass + 1)); fi
if grep -Fq -- 'v5.1.63: 扩展模块' "$manager_file"; then echo "  ❌ 扩展波次纳入串行块应已移除"; fail=$((fail + 1)); else echo "  ✅ 扩展波次纳入串行块已移除"; pass=$((pass + 1)); fi
chk "首页错峰槽位7仍触发扩展模块(功能保留)" '[[AntForestExtModules sharedInstance] runAllRegisteredModules];' "$manager_file"

echo "[3/5] 串行覆盖单步等待（v5.1.76 回退到 90s，5.1.62 行为）..."
if grep -Fq -- '15s单步放行' "$manager_file"; then echo "  ❌ 15s文案应已回退为90s"; fail=$((fail + 1)); else echo "  ✅ 15s文案已回退为90s"; pass=$((pass + 1)); fi
chk "日志文案恢复 90s 单步放行" '90s单步放行 + 6min整轮看门狗' "$manager_file"
chk "单步等待阈值恢复 90s" 'if (nowS5114 - waitSince5114 < 90.0) {' "$manager_file"

echo "[4/5] 扩展模块每日额度（v5.1.75 定制版收回 5.1.62 水平）..."
if grep -Fq -- '? 48 : kAFExtMaxPerDay' "$ext_file"; then echo "❌ 48次分支应已移除"; exit 1; fi
chk "有效模块额度已收回10次/天, 支持成功模块48分支已不存在" '? 30 : kAFExtMaxPerDay;' "$ext_file"
chk "无效模块仍保留 4 次熔断" 'kAFExtFailThreshold' "$ext_file"

echo "[5/5] 蚂蚁新村加速产币日志：显示产速 memo..."
chk "结论行合并产速 memo" 'afGotShow63' "$ext_file"
chk "产速关键词合并逻辑" '[memo rangeOfString:@"产速"].location != NSNotFound' "$ext_file"

if [ "$fail" -gt 0 ]; then
    echo "❌ v5.1.63 patrol/ext schedule checks failed: $fail failed / $pass passed"
    exit 1
fi
echo "✅ v5.1.63 patrol/ext schedule checks passed ($pass checks)!"
exit 0
