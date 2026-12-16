#!/bin/sh
# v5.1.89 全局重型发包闸门 + 能量扫描/PK榜优先级最高
#   闸门逻辑在 af5189_replay/antforest 上验证（游戏规则用干净重放后的源码）
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-$ROOT/antforest}"
M="$SRC/AntForestManager.m"
E="$SRC/AntForestExtModules.m"

echo "== v5.1.89 闸门检查 =="

# 1. 高优先级写端: 能量扫描起点写统一闸门(只写不读)
grep -q 'setDouble:now forKey:@"afHeavyBulkTs89"' "$M" || { echo "FAIL scan write missing"; exit 1; }
# 2. 高优先级写端: PK榜批量发包写统一闸门
grep -q 'setDouble:afPkLaunchNow forKey:@"afHeavyBulkTs89"' "$M" || { echo "FAIL pk write missing"; exit 1; }
# 3. 低优先级读端: wave起点读统一闸门
grep -q 'doubleForKey:@"afHeavyBulkTs89"' "$E" || { echo "FAIL wave read missing"; exit 1; }

# 4. 高优先级线不得出现读闸门(扫描方法体内不含 doubleForKey afHeavyBulkTs89)
#    扫描方法 13594~13930 区间内不应出现读闸门
sed -n '13594,13930p' "$M" | grep -q 'doubleForKey:@"afHeavyBulkTs89"' && { echo "FAIL scan reads gate (should only write)"; exit 1; } || true

# 5. wave 读端应恰好 2 处 (起点 offset + 每模块 tick)
n=$(grep -c 'doubleForKey:@"afHeavyBulkTs89"' "$E")
[ "$n" -eq 2 ] || { echo "FAIL wave read count=$n expected 2"; exit 1; }

# 6. 闸门时间戳写端恰好 2 处 (扫描 + PK)
m=$(grep -c 'forKey:@"afHeavyBulkTs89"' "$M")
[ "$m" -eq 2 ] || { echo "FAIL gate write count=$m expected 2"; exit 1; }

# 7. 红线: 未修改 60s 让路窗口(两处仍是 < 60.0), 未提额/未加并发
grep -q 'nowDispatch74 - pkBulkTs87 < 60.0' "$E" || { echo "FAIL offset window changed"; exit 1; }
grep -q '(nowTick88 - pkTsTick88) < 60.0' "$E" || { echo "FAIL tick window changed"; exit 1; }

# 8. 保留 PK 榜自身门槛 300s / 扫描 90s 去重不变
grep -q 'afPkLaunchNow - gAfPkLastLaunchTs < 300.0' "$M" || { echo "FAIL pk 300s gate changed"; exit 1; }
grep -q 'nowFg68 - sAfLastFgScan68 > 90.0' "$M" || { echo "FAIL scan 90s dedup changed"; exit 1; }

# 9. v5.1.88 的13模块删除仍在(注册数组不含已删模块)
grep -q '@"ancienttree"' "$E" && echo "WARN ancienttree appears (check context)" || true

echo "PASS v5.1.89 gate: 2 writes(scan+pk, priority), 2 reads(wave), 60s window intact, redlines kept"
