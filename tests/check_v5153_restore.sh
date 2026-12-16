#!/bin/sh
# 小鸡睡觉形态自检 + 捐蛋核实 + 构建一致性
# 背景变更:
#   v5.1.53 从 v5.1.31 恢复整批 v5.1.23~31 睡眠修复(端到端验证/桥校验/家庭别墅升级/失败封顶)。
#   曾短暂按用户要求回退到 v5.1.22 简单实现, 但用户最终明确: 成功判定与失败处理要与 v5.2.0 一致
#     (即端到端状态验证 + 3次/天失败封顶), 故撤销回退, 恢复 v5.2.0 原样复杂版睡眠逻辑。
#   本检查确保: v5.2.0 复杂睡眠组完整存在(verify/bridge/fallback/cap), 回退不会误删, 防静默丢失。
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

echo "[sleep/1] v5.2.0 复杂形态头文件声明..."
chk "afCacheChickenSleepInfo522 头文件声明缺失" 'afCacheChickenSleepInfo522:(NSDictionary *)raw;' "$hdr"
chk "afHandleChickenSleepResult522 头文件声明缺失" 'afHandleChickenSleepResult522:(NSDictionary *)raw;' "$hdr"
chk "afChickenSleepTick522 头文件声明缺失" 'afChickenSleepTick522;' "$hdr"
chk "afTryChickenSleep518WithRaw 声明缺失" 'afTryChickenSleep518WithRaw:' "$hdr"
chk "afHandleSleepVerify527 端到端验证声明缺失" 'afHandleSleepVerify527' "$hdr"

echo "[sleep/2] v5.2.0 复杂睡眠组实现存在(端到端验证/桥校验/家庭别墅/失败封顶)..."
for sym in \
  afSleepSkip522 afTryChickenSleep518WithRaw afCacheChickenSleepInfo522 \
  afHandleChickenSleepResult522 afChickenSleepTick522 \
  afHandleSleepVerify527 afChickenSleepFallbackPersonal523 afFindStr525 \
  sSleepPending524 sSleepBridge523 afSleepBridgeAlive524; do
  chk "v5.2.0 复杂睡眠符号缺失: $sym" "$sym" "$mgr"
done
chk "端到端验证状态回读缺失(countDown)" 'countDown' "$mgr"
chk "端到端验证状态回读缺失(hasSleepToday)" 'hasSleepToday' "$mgr"
chk "3次/天失败封顶缺失" 'afChickenSleepVerifyFail527_' "$mgr"

echo "[sleep/3] 跳过日志每日去重已去掉(每次跳过都可见)..."
nochk "跳过日志仍有每日去重, 应删除" 'boolForKey:k522]) return' "$mgr"
chk "跳过日志 recordStage 缺失" '小鸡睡觉：跳过' "$mgr"

echo "[sleep/4] PortEntry 回包路由为 v5.2.0 复杂形态..."
chk "sleepq518 路由缺失" 'rpc_manor_sleepq518_' "$entry"
chk "sleepdo518 回包解析缺失" 'rpc_manor_sleepdo518_' "$entry"
chk "家庭别墅回包路由缺失(fam526)" 'rpc_manor_fam526_' "$entry"
chk "端到端验证回包路由缺失(sleepv527)" 'rpc_manor_sleepv527_' "$entry"
chk "端到端验证回包调用缺失" 'afHandleSleepVerify527:dict' "$entry"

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

echo "✅ v5.2.0 complex sleep (verify/bridge/fallback/3perday) + donation verification + build consistency checks passed! (version=$ver, payload=$pay)"
