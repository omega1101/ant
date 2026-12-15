#!/bin/sh
# v5.1.66 回归：保护地巡护/掷骰线修复 + 乐园限时福利/可选玩法对齐 v3.3.1
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
cnt() { n=$(grep -Fc "$2" "$1" || true); if [ "$n" -lt "$3" ]; then echo "FAIL: $4 (count=$n < $3)"; exit 1; fi; echo "ok: $4 (count=$n)"; }

chk "$M" 'if (!code.length && !name.length) {' '巡护单日锁按动物维度判定（全局锁只做无参兜底）'
chk "$M" 'BOOL afLyLikeScene66' '乐园限时福利场景(COMMON/GAME)与乐园同等对待'
cnt "$M" 'self.jsBridge ?: self.monopolyBridge ?: self.rewardTaskBridge' 2 '巡护探测/收取桥兜底含领奖桥'
chk "$M" 'PSDJsBridge *animalBridge66 = self.jsBridge ?: self.monopolyBridge ?: self.rewardTaskBridge;' '经典动物能量收取桥兜底'
chk "$M" 'safeFlushBridge:animalBridge66 message:argClassic' '经典动物收取走桥兜底发送'
chk "$M" 'if (force || (nowMT3113 - sLastMonoT3113 >= 300.0)) {' '掷骰道具查询 force 立即触发'
chk "$M" '触发 triggerHomePageProps force=' '掷骰触发诊断日志'
chk "$M" '[afm queryUsingCreatureInfo]; // v5.1.66: 切前台同时探测巡护动物能量' '切前台探测巡护动物'
chk "$M" 'rpc_ly_optcommon66_' '乐园限时福利 queryOptionalPlay(COMMON)'
chk "$M" 'rpc_ly_optplay66_' '乐园限时福利 queryOptionalPlay(H5 NORMAL)'
chk "$M" 'ANTFOREST_COMMON' '乐园限时福利 COMMON 场景码'
chk "$M" 'afLyOptionalTypes66' '限时福利任务身份集合'
chk "$M" 'afOptRisk66' '限时福利真实交易类拦截（充值/下单/开宝箱）'
chk "$M" 'argLeyuanOpenGreen66' '乐园领奖补发 opengreen ignoreLimit=true'
chk "$M" 'argAd66' '寻宝 XLIGHT/AD_ 补发 ADBASICLIB finishTask'
chk "$M" 'ADBASICLIB' 'ADBASICLIB 来源字段'
echo "ALL PASS v5166"
