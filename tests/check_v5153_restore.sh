#!/bin/sh
# v5.1.53: 睡眠修复组 + 捐蛋核实恢复自检
# 背景: v5.1.32 回退到 v5.1.22 基线时整批抹掉 v5.1.23~31 的睡眠/捐蛋修复；
#       v5.1.53 从 v5.1.31 原样恢复。本检查在 CI 打完 payload 之后运行，
#       防止任何一环(头文件声明/回包路由/核实逻辑)再次静默丢失。
set -e
root="$(dirname "$0")/.."
mgr="$root/antforest/AntForestManager.m"
hdr="$root/antforest/AntForestManager.h"
entry="$root/PortEntry.m"
ext="$root/antforest/AntForestExtModules.m"
mk="$root/Makefile"

chk() { # chk <描述> <固定字符串> <文件>
  if ! grep -Fq "$2" "$3"; then
    echo "FAIL: $1"
    exit 1
  fi
}

echo "[v5.1.53/1] Checking sleep group header declarations..."
chk "afHandleSleepVerify527 头文件声明缺失（v5.1.53 CI 曾因此编译失败）" 'afHandleSleepVerify527:(NSDictionary *)raw;' "$hdr"
chk "afCacheChickenSleepInfo522 头文件声明缺失" 'afCacheChickenSleepInfo522:(NSDictionary *)raw;' "$hdr"
chk "afHandleChickenSleepResult522 头文件声明缺失" 'afHandleChickenSleepResult522:(NSDictionary *)raw;' "$hdr"
chk "afChickenSleepTick522 头文件声明缺失" 'afChickenSleepTick522;' "$hdr"
chk "afTryChickenSleep518WithRaw 头文件声明缺失" 'afTryChickenSleep518WithRaw:(NSDictionary *)raw bridge:(id)bridge;' "$hdr"

echo "[v5.1.53/2] Checking sleep group implementation..."
for sym in \
  sSleepBridge523 sSleepPending524 sSleepPendingCross524 sSleepVerifyPending527 \
  sSleepAwaitFamily525 sSleepAwaitDay525 sSleepAwaitBridge525 sSleepAwaitUrl525 sSleepUrl523 \
  afFindStr525 afSleepBridgeAlive524 afSleepSkip522 \
  afTryChickenSleep518WithRaw afCacheChickenSleepInfo522 afChickenSleepFallbackPersonal523 \
  afHandleSleepVerify527 afHandleChickenSleepResult522 afChickenSleepTick522; do
  chk "睡眠组符号缺失: $sym" "$sym" "$mgr"
done

echo "[v5.1.53/3] Checking sleep response routing..."
for key in rpc_manor_fam526_ rpc_manor_famq526_ enterFamily queryFamilyInfo rpc_manor_sleepv527_; do
  chk "回包路由缺失: $key" "$key" "$entry"
done

echo "[v5.1.53/4] Checking donation verification..."
chk "捐蛋核实二次复查缺失" "push('com.alipay.antfarm.listActivityInfo'" "$ext"
chk "捐蛋核实 donationTotal 比对缺失" "first(vv,'donationTotal',-1)" "$ext"
chk "捐蛋核实未通过分支缺失" '捐蛋回包ok但未核实' "$ext"

echo "[v5.1.53/5] Checking reading references stay cleared (P0 no regression)..."
for f in "$entry" "$mgr" "$ext"; do
  if grep -Eiq 'AFBookRead|zhangwenwh|shuqireader|afBookScheduled' "$f"; then
    echo "FAIL: 无纸化阅读引用回潮: $f"
    exit 1
  fi
done

echo "[v5.1.53/6] Checking version consistency..."
chk "Makefile 版本不是 v5.1.53" 'VERSION := v5.1.53' "$mk"
chk "版本标签不是 v5.1.53" '当前版本：v5.1.53 正式版' "$entry"
chk "日志头构建号不是 v5.1.53" '构建=v5.1.53' "$entry"

echo "✅ v5.1.53 sleep group + donation verification checks passed!"
