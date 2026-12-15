#!/bin/sh
set -eu

source_file="$(dirname "$0")/../antforest/AntForestManager.m"
entry_file="$(dirname "$0")/../PortEntry.m"

chk() {
  if ! grep -Fq -- "$2" "$3"; then
    echo "FAIL: $1 (missing: $2)"
    exit 1
  fi
}

# 1) 海洋“玩一玩 / 专区游戏 / 连续N天”类任务识别与前置跳过
chk "缺少海洋手动任务识别函数" 'afOceanTaskNeedsManual58' "$source_file"
chk "手动任务识别缺少玩一玩/专区游戏关键词" '@"玩一玩", @"专区游戏", @"小游戏", @"玩游戏", @"寻道大千"' "$source_file"
chk "缺少海洋进度解析函数" 'afOceanProgressState58' "$source_file"
chk "海洋主流程未跳过需手动任务" '需真实游玩或跨天累计，无法自动完成，已跳过' "$source_file"
chk "通用任务列表未过滤需手动海洋任务" 'afOceanTaskNeedsManual58(taskType, taskTitle, afDesc58)' "$source_file"

# 2) 潘多拉副本任务列表不参与主任务进度/自动完成
chk "海洋主任务请求未打 oceanmain 标记" 'rpc_oceanmain_%@.%@' "$source_file"
chk "海洋副本请求未打 oceanavatar 标记" 'rpc_oceanavatar_%@.%@' "$source_file"
chk "分发处未忽略 oceanavatar 回包" '![respId containsString:@"oceanavatar"]' "$source_file"
chk "回包未过滤 AVATAR 场景" 'rangeOfString:@"AVATAR"' "$source_file"

# 3) 海洋进度按服务端主列表真实状态显示
chk "缺少服务端进度统计键 total" 'afp_ocean_srv_total_%@' "$source_file"
chk "缺少服务端进度统计键 done" 'afp_ocean_srv_done_%@' "$source_file"
chk "缺少服务端进度统计键 manual" 'afp_ocean_srv_manual_%@' "$source_file"
chk "进度行未标注无法自动完成项数" '无法自动完成 %ld 项' "$source_file"
chk "进度行未使用服务端模式" 'afOceanSrvMode58' "$source_file"
chk "海洋分母未按任务去重" 'afPendingKeys58' "$source_file"
chk "规划分母未按任务去重" 'afPlanKeys58' "$source_file"

# 4) 避免每次进首页重复报“全部领取完毕”
chk "缺少每日已处理日志去重键" 'afp_ocean_alldone_log_%@_%ld' "$source_file"
chk "缺少剩余需手动任务文案" '今日可自动完成项已处理，剩余 %ld 项需手动/跨天' "$source_file"

# 5) 速览解析无法自动完成项数
chk "速览未解析无法自动完成项数" '无法自动完成 ' "$entry_file"
chk "速览未兼容含跳过计数" '含跳过' "$entry_file"

echo "✅ All v5.1.58 ocean manual-task / progress checks passed!"
