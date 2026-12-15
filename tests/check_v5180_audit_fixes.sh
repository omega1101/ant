#!/bin/sh
# v5.1.80 审计修复回归测试：
#   1) 森林乐园宝箱僵尸开关接真：runModule:gtreasure 检查 enableGameTreasure
#   2) 死代码清理：reading/parcel 字典元数据项与自检分支已移除(动作链作为历史留痕保留)
#   3) 蚂蚁新村解嵌套：sign.today 与 task.list 各自独立发包
set -eu

ext="$(dirname "$0")/../antforest/AntForestExtModules.m"

echo "[v5.1.80/1] gtreasure 僵尸开关接真..."
grep -Fq 'if ([mid isEqualToString:@"gtreasure"] && ![[AntForestManager sharedInstance] enableGameTreasure]) return;' "$ext"

echo "[v5.1.80/2] reading/parcel 死配置清理..."
# 字典元数据项(标题/操作/URL/请求/appName/描述)不得残留
if grep -Fq '@"reading":    @"阅读森林",' "$ext"; then
  echo "FAIL: reading 标题字典项仍在"; exit 1
fi
if grep -Fq '@"parcel":       @"快递旅程",' "$ext"; then
  echo "FAIL: parcel 标题字典项仍在"; exit 1
fi
if grep -Fq '@"reading":    @"com.alipay.antbookpromo.taskcenter.queryTaskCenterPage",' "$ext"; then
  echo "FAIL: reading 操作字典项仍在"; exit 1
fi
if grep -Fq '@"parcel":       @"alipay.mobile.logisticsinteraction.account.queryPointAccount",' "$ext"; then
  echo "FAIL: parcel 操作字典项仍在"; exit 1
fi
if grep -Fq '@"reading":    @"阅读森林累计能量' "$ext"; then
  echo "FAIL: reading 自检分支仍在"; exit 1
fi
# 描述字典里的中文串不得残留
if grep -Fq '阅读森林：任务中心领奖' "$ext"; then
  echo "FAIL: reading 描述字典项仍在"; exit 1
fi

echo "[v5.1.80/3] 蚂蚁新村 sign.today 与 task.list 解嵌套..."
grep -Fq "push('com.alipay.antstall.sign.today',[{source:S,systemType:ST,version:V}],function(){});" "$ext"
grep -Fq "push('com.alipay.antstall.task.list',[{source:S,systemType:ST,version:V}],function(r2){" "$ext"
grep -Fq 'v5.1.80: 蚂蚁新村领奖解嵌套' "$ext"

echo "v5.1.80 audit fixes: OK"
