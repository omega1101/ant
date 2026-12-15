#!/bin/sh
# 睡眠修复组 + 捐蛋核实 + 构建一致性 自检
# 背景: v5.1.32 回退到 v5.1.22 基线时整批抹掉 v5.1.23~31 的睡眠/捐蛋修复; v5.1.53 从 v5.1.31 原样恢复。
#       本检查在 CI 打完 payload 之后运行。版本号从 build.yml 的 VERSION 动态读取(不再写死),
#       防止头文件声明 / 回包路由 / 核实逻辑 / 关键修复再次静默丢失。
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

echo "[sleep/1] 头文件声明 (含 v5.1.54 nullable)..."
chk "afHandleSleepVerify527 头文件声明缺失（v5.1.53 CI 曾因此编译失败）" 'afHandleSleepVerify527:(NSDictionary *)raw;' "$hdr"
chk "afCacheChickenSleepInfo522 头文件声明缺失" 'afCacheChickenSleepInfo522:(NSDictionary *)raw;' "$hdr"
chk "afHandleChickenSleepResult522 头文件声明缺失" 'afHandleChickenSleepResult522:(NSDictionary *)raw;' "$hdr"
chk "afChickenSleepTick522 头文件声明缺失" 'afChickenSleepTick522;' "$hdr"
chk "afTryChickenSleep518WithRaw 声明缺失或丢了 nullable" 'afTryChickenSleep518WithRaw:(NSDictionary * _Nullable)raw bridge:(id _Nullable)bridge;' "$hdr"

echo "[sleep/2] 睡眠组实现..."
for sym in \
  sSleepBridge523 sSleepPending524 sSleepPendingCross524 sSleepVerifyPending527 \
  sSleepAwaitFamily525 sSleepAwaitDay525 sSleepAwaitBridge525 sSleepAwaitUrl525 sSleepUrl523 \
  afFindStr525 afSleepBridgeAlive524 afSleepSkip522 \
  afTryChickenSleep518WithRaw afCacheChickenSleepInfo522 afChickenSleepFallbackPersonal523 \
  afHandleSleepVerify527 afHandleChickenSleepResult522 afChickenSleepTick522; do
  chk "睡眠组符号缺失: $sym" "$sym" "$mgr"
done

echo "[sleep/3] 回包路由..."
for key in rpc_manor_fam526_ rpc_manor_famq526_ enterFamily queryFamilyInfo rpc_manor_sleepv527_; do
  chk "回包路由缺失: $key" "$key" "$entry"
done

echo "[sleep/4] 捐蛋核实..."
chk "捐蛋核实二次复查缺失" "push('com.alipay.antfarm.listActivityInfo'" "$ext"
chk "捐蛋核实 donationTotal 比对缺失" "first(vv,'donationTotal',-1)" "$ext"
chk "捐蛋核实未通过分支缺失" '捐蛋回包ok但未核实' "$ext"

echo "[sleep/5] v5.1.54 审计修复防回退..."
chk "看门狗占位时长(清零后再算)回退: afStale521" 'afStale521' "$mgr"
chk "家庭回退额度后置/桥存活校验回退" 'afSleepBridgeAlive524(b523)' "$mgr"
chk "受理未生效 3 次/天上限回退" 'afChickenSleepVerifyFail527_' "$mgr"
chk "回包失败计数真实累计回退" 'cfN522' "$mgr"
chk "afFindStr525 确定化遍历回退" 'pri525' "$mgr"
if grep -nE '%\.[0-9]+@' "$entry" "$mgr" "$ext" >/dev/null 2>&1; then
  echo "FAIL: 仍有 %.NN@ 未定义行为格式串(clang -Wformat)"
  grep -nE '%\.[0-9]+@' "$entry" "$mgr" "$ext" | head -5
  exit 1
fi

echo "[sleep/6] 无纸化阅读引用保持为 0 (P0 不回潮)..."
for f in "$entry" "$mgr" "$ext"; do
  if grep -Eiq 'AFBookRead|zhangwenwh|shuqireader|afBookScheduled' "$f"; then
    echo "FAIL: 无纸化阅读引用回潮: $f"
    exit 1
  fi
done

echo "[sleep/7] 构建一致性..."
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

echo "✅ sleep group + donation verification + build consistency checks passed! (version=$ver, payload=$pay)"
