#!/bin/sh
# v5.1.79: 切号后捐蛋/捐步被误判"今日已捐"而跳过 —— DK按账号UID隔离
M="antforest/AntForestExtModules.m"

chk()  { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "=== v5.1.79 切号隔离修复 ==="

# ① 捐蛋 DK key 拼 UID
chk "$M" "'__afeg_v478_eggs_'+UID+'_'+new Date" '捐蛋DK按UID隔离（切号后各账号独立）'

# ② 捐步 DK key 拼 UID
chk "$M" "'__afeg_v474_walk_'+UID+'_'+new Date" '捐步DK按UID隔离'

# ③ 旧的无UID DK 定义已不存在
nochk "$M" "'__afeg_v478_eggs_'+new Date" '旧捐蛋DK(无UID)已移除'
nochk "$M" "'__afeg_v474_walk_'+new Date" '旧捐步DK(无UID)已移除'

# ④ UID 注入点有 lastKnownUserId 兜底（切号瞬间myUserId未就绪）
chk "$M" 'if (!uid.length) uid = [[NSUserDefaults standardUserDefaults] stringForKey:@"lastKnownUserId"]' 'uid注入点有lastKnownUserId兜底'

# ⑤ 公共脚本前缀仍注入 var UID（DK 依赖它）
chk "$M" "var UID='%@',AFAPP" '公共脚本注入var UID'

echo "ALL PASS check_v5179_dk_uid_scope"
