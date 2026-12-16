#!/bin/sh
# v5.1.83 回归：从扩展领奖注册数组移除 7 个长期领不到/空转发包的模块
#   删除: dodo/loanpromo/orchard/orchardsign/orchardfert/orcharddraw/memberforest
#   动作链/字典全部保留(测试依赖+可逆), 只改 AFExtModuleIds 注册 -> 不再进入 wave 派发/发包。
#   保留有真实领取记录: antstall/sports/goldenbean/neverland/eggsdonate/walkdonate/sesame
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
E="$ROOT/antforest/AntForestExtModules.m"
# 截取 AFExtModuleIds 函数体作为注册区, 避免与动作链/字典里的同名 mid 混淆
REG=$(sed -n '/AFExtModuleIds(void)/,/^}/p' "$E")
has() { printf '%s' "$REG" | grep -Fq -- "$1"; }
chk() { if ! has "$1"; then echo "FAIL: $2"; exit 1; fi; echo "ok: $2"; }
nochk() { if has "$1"; then echo "FAIL(不应存在): $2"; exit 1; fi; echo "ok: $2"; }

echo "--- 7 个无效模块已从注册移除 ---"
nochk '"dodo"'       'dodo 神奇物种 已移除'
nochk '"loanpromo"'  'loanpromo 消费金推广 已移除'
nochk '"orchard"'    'orchard 果园增强 已移除'
nochk '"orchardsign"'   'orchardsign 果园签到 已移除'
nochk '"orchardfert"'   'orchardfert 果园领肥料包 已移除'
nochk '"orcharddraw"'   'orcharddraw 果园抽奖 已移除'
nochk '"memberforest"'  'memberforest 会员森林合种树 已移除'

echo "--- 有领取记录的模块必须保留 ---"
for mid in antstall sports goldenbean neverland eggsdonate walkdonate sesame; do
  chk "\"$mid\"" "保留 $mid"
done

echo "--- 相似ID不得误删 ---"
chk '"dodosocial"'       'dodosocial 未误删'
chk '"orcharddrawtimes"' 'orcharddrawtimes 未误删'
chk '"orchardplay"'      'orchardplay 未误删'
echo "注册模块总数: $(printf '%s' "$REG" | grep -o '\"[a-z][a-z0-9]*\"' | wc -l | tr -d ' ')"

echo "--- 动作链/字典保留(测试依赖, 可逆) ---"
if ! grep -Fq 'if ([mid isEqualToString:@"dodo"])' "$E"; then echo "FAIL: dodo动作链应保留"; exit 1; fi
echo "ok: dodo 动作链仍在(不删代码)"
if ! grep -Fq '@"loanpromo":  @"消费金推广"' "$E"; then echo "FAIL: loanpromo字典应保留"; exit 1; fi
echo "ok: loanpromo 字典项仍在(可逆)"

echo "ALL PASS v5183 (7个无效扩展模块注册移除)"
