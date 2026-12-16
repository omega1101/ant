#!/bin/sh
# 小鸡睡觉形态自检 + 捐蛋核实 + 构建一致性
# 背景变更:
#   v5.1.53 曾从 v5.1.31 恢复整批 v5.1.23~31 睡眠修复(端到端验证/桥校验/家庭别墅升级/失败封顶)。
#   按用户明确要求, v5.2.0 将小鸡睡觉整体回退到 v5.1.22 最初简单实现:
#     - 发出 sleep 包即 setBool:YES 占当日名额 + recordStage "小鸡睡觉🛌" (发出即算成功, 可能谎报)
#     - 删除 afHandleSleepVerify527 / afChickenSleepFallbackPersonal523 / afFindStr525 等复杂符号
#     - PortEntry 回包路由去掉 fam/enterFamily/queryFamilyInfo/sleepv527
#   本检查确保: v5.1.22 简单形态完整存在, 且复杂符号不回潮, 防两条路径都静默丢失。
#   版本号从 build.yml 的 VERSION 动态读取(不写死)。
set -e
root="$(dirname "$0")/.."
mgr="$root/antforest/AntForestManager.m"
hdr="$root/antforest/AntForestManager.h"
entry="$root/PortEntry.m"
ext="$root/antforest/AntForestExtModules.m"
mk="$root/Makefile"
yml="$root/.github/workflows/build.yml"

chk() { # chk <描述> <固定字符串> <文件>
  if ! grep -Fq "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}
nochk() { # nochk <描述> <固定字符串> <文件> —— 断言字符串不存在
  if grep -Fq "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}

echo "[sleep/1] v5.1.22 简单形态头文件声明..."
chk "afCacheChickenSleepInfo522 头文件声明缺失" 'afCacheChickenSleepInfo522:(NSDictionary *)raw;' "$hdr"
chk "afHandleChickenSleepResult522 头文件声明缺失" 'afHandleChickenSleepResult522:(NSDictionary *)raw;' "$hdr"
chk "afChickenSleepTick522 头文件声明缺失" 'afChickenSleepTick522;' "$hdr"
chk "afTryChickenSleep518WithRaw 声明缺失" 'afTryChickenSleep518WithRaw:' "$hdr"
nochk "afHandleSleepVerify527 声明应随回退删除, 却回潮" 'afHandleSleepVerify527' "$hdr"

echo "[sleep/2] v5.1.22 简单睡眠组实现存在..."
for sym in \
  afSleepSkip522 afTryChickenSleep518WithRaw afCacheChickenSleepInfo522 \
  afHandleChickenSleepResult522 afChickenSleepTick522; do
  chk "v5.1.22 睡眠组符号缺失: $sym" "$sym" "$mgr"
done
chk "发出即算成功(占当日名额)缺失" 'setBool:YES forKey:dk518' "$mgr"
chk "小鸡睡觉🛌 日志缺失" '小鸡睡觉🛌' "$mgr"
chk "白天不睡门槛缺失" '白天不睡（20:00~次日07:59）' "$mgr"

echo "[sleep/3] 复杂睡眠符号应清除(防回潮)..."
for sym in \
  afHandleSleepVerify527 afChickenSleepFallbackPersonal523 afFindStr525 \
  sSleepPending524 sSleepBridge523 afSleepBridgeAlive524 sSleepVerifyPending527 \
  afChickenSleepVerifyFail527_ cfN522 pri525; do
  nochk "复杂符号不应存在: $sym" "$sym" "$mgr"
done

echo "[sleep/4] PortEntry 回包路由为 v5.1.22 形态..."
chk "sleepq518 路由缺失" 'rpc_manor_sleepq518_' "$entry"
chk "sleepdo518 回包解析缺失" 'rpc_manor_sleepdo518_' "$entry"
for key in rpc_manor_fam526_ rpc_manor_famq526_ rpc_manor_sleepv527_; do
  nochk "复杂回包路由应清除: $key" "$key" "$entry"
done

echo "[sleep/5] 捐蛋核实..."
chk "捐蛋核实二次复查缺失" "push('com.alipay.antfarm.listActivityInfo'" "$ext"
chk "捐蛋核实 donationTotal 比对缺失" "first(vv,'donationTotal',-1)" "$ext"
chk "捐蛋核实未通过分支缺失" '捐蛋回包ok但未核实' "$ext"

echo "[sleep/6] 通用审计修复保持(与睡眠回退无关)..."
chk "看门狗占位时长(清零后再算)回退: afStale521" 'afStale521' "$mgr"
if grep -nE '%\.[0-9]+@' "$entry" "$mgr" "$ext" >/dev/null 2>&1; then
  echo "FAIL: 仍有 %.NN@ 未定义行为格式串(clang -Wformat)"
  grep -nE '%\.[0-9]+@' "$entry" "$mgr" "$ext" | head -5
  exit 1
fi

echo "[sleep/7] 无纸化阅读引用保持为 0 (P0 不回潮)..."
for f in "$entry" "$mgr" "$ext"; do
  if grep -Eiq 'AFBookRead|zhangwenwh|shuqireader|afBookScheduled' "$f"; then
    echo "FAIL: 无纸化阅读引用回潮: $f"
    exit 1
  fi
done

echo "[sleep/8] 构建一致性..."
if ! grep -Eq '^SOURCES *:=.*AntForestExtModules\.m' "$mk"; then
  echo "FAIL: Makefile SOURCES 缺 AntForestExtModules.m(会让主路径编译少掉整个扩展模块)"
  exit 1
fi
ver=$(sed -n 's/^  VERSION: \(v[0-9.]*\).*/\1/p' "$yml" | head -1)
[ -n "$ver" ] || { echo "FAIL: build.yml 读不到 VERSION"; exit 1; }
chk "Makefile 版本与 build.yml($ver) 不一致" "VERSION := $ver" "$mk"
chk "版本标签与 build.yml($ver) 不一致" "当前版本：$ver 正式版" "$entry"
chk "日志头构建号与 build.yml($ver) 不一致" "构建=$ver · 诊断模式=" "$entry"
pay=$(sed -n "s/.*open('\(af_payload_[^']*\)'.*/\1/p" "$yml" | head -1)
[ -n "$pay" ] || { echo "FAIL: build.yml 读不到 payload 文件名"; exit 1; }
[ -f "$root/$pay" ] || { echo "FAIL: build.yml 引用的 payload 不存在: $pay"; exit 1; }

echo "✅ v5.1.22 sleep shape + donation verification + build consistency checks passed! (version=$ver, payload=$pay)"
