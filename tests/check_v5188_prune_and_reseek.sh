#!/bin/sh
# v5.1.88 回归：
#   1) 从注册数组删除 13 个多轮0领取纯空转模块(降低扩展wave无效发包密度,防弹VPN/降限流)
#   2) wave 二次错峰: 每模块派发前再核对PK时间戳, wave先于PK发起时仍顺延(修v5.1.87只在起点查一次的缺陷)
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
E="$ROOT/antforest/AntForestExtModules.m"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 1 删除13个纯空转模块(只看注册区) ---"
REG=$(sed -n '/AFExtModuleIds(void)/,/^}/p' "$E")
for mid in ancienttree giftbox shield creditscore goldenball animalpiece makesnack orchardplot drawmachine oceanpiece miner harvestegg chickendiary; do
    if echo "$REG" | grep -Fq "\"$mid\""; then echo "FAIL: 注册区仍含 $mid"; exit 1; fi
done
echo "ok: 13个空转mid均已从注册数组移除"
for mid in pvp vitality antstall eggsdonate walkdonate greenfinance youth antinsurance merchant town sports goldenbean sesame; do
    echo "$REG" | grep -Fq "\"$mid\"" || { echo "FAIL: 保留项 $mid 被误删"; exit 1; }
done
echo "ok: 1V1/活力/蚂蚁新村/捐蛋捐步/有效模块全部保留"
chk "$E" 'v5.1.88: 删除 ancienttree 古树保护' '删除标注保留(可逆)'
chk "$E" '@"ancienttree":  @"古树保护"' '标题字典保留 ancienttree(可逆)'
chk "$E" 'alipay.greenmatrix.rpc.h5.ancienttree.homePage' '动作链保留 ancienttree(可逆)'

echo "--- 2 wave 二次错峰(修起点单次读的缺陷) ---"
# v5.1.89: wave 读端由 afPkLastBulkTs87 统一为闸门键 afHeavyBulkTs89(扫描/PK共用); 断言兼容两者
if grep -Fq 'doubleForKey:@"afHeavyBulkTs89"' "$E"; then GATEKEY='afHeavyBulkTs89'; else GATEKEY='afPkLastBulkTs87'; fi
chk "$E" "doubleForKey:@\"$GATEKEY\"];" '每模块派发前重读闸门时间戳'
chk "$E" 'if (pkTsTick88 > nowDispatch74 && pkTsTick88 <= nowTick88' '仅在本轮起点之后高优先级发包时才顺延'
chk "$E" 'NSTimeInterval defer88 = (pkTsTick88 + 60.0) - nowTick88;' '顺延到高优先级发包后60s'
chk "$E" "doubleForKey:@\"$GATEKEY\"]" 'v5.1.87起点错峰仍在(闸门键)'

echo "ALL PASS v5188 (删13空转模块 + wave二次错峰)"
