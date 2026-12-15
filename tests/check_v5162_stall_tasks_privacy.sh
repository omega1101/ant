#!/bin/sh
# v5.1.62: 新村任务/摆摊全链路 + 移除插件内 GitHub 仓库线索
set -u
source_file="${1:-antforest/AntForestExtModules.m}"
manager_file="${2:-antforest/AntForestManager.m}"
header_file="${3:-antforest/AntForestManager.h}"
pass=0
fail=0
for f in "$source_file" "$manager_file" "$header_file"; do
    if [ ! -f "$f" ]; then
        echo "❌ source file not found: $f"
        exit 1
    fi
done
chk() {
    desc="$1"
    needle="$2"
    file="$3"
    if grep -Fq -- "$needle" "$file"; then
        echo "  ✅ $desc"
        pass=$((pass + 1))
    else
        echo "  ❌ $desc"
        fail=$((fail + 1))
    fi
}
chk_not() {
    desc="$1"
    needle="$2"
    file="$3"
    if grep -Fq -- "$needle" "$file"; then
        echo "  ❌ $desc"
        fail=$((fail + 1))
    else
        echo "  ✅ $desc"
        pass=$((pass + 1))
    fi
}

echo "[1/4] 蚂蚁新村任务：对齐官方 antiep 通道（加速产币任务）..."
chk "签到保留" "com.alipay.antstall.sign.today" "$source_file"
chk "读取 taskModels 真实任务" "taskModels" "$source_file"
chk "TODO 走 antiep.finishTask" "com.alipay.antiep.finishTask" "$source_file"
chk "完成/领奖走 antiep.receiveTaskAward" "com.alipay.antiep.receiveTaskAward" "$source_file"
chk "ANTSTALL_TASK 场景" "sceneCode:'ANTSTALL_TASK',source:'AST'" "$source_file"
chk "读取产速奖励 incAwardCount" "incAwardCount" "$source_file"
chk "跳过邀请注册" "ANTSTALL_NORMAL_INVITE_REGISTER" "$source_file"
chk "跳过分享助力" "ANTSTALL_P2P_DAILY_SHARER" "$source_file"
chk "旧接口保留兜底" "com.alipay.antstall.task.finish" "$source_file"

echo "[2/4] 新村摆摊：结算/收摊重摆/赶人/收肥料/丢肥料/贴罚单..."
chk "查自家摊位列表 shop.list" "com.alipay.antstall.shop.list" "$source_file"
chk "金币满判定 fullShow" "fullShow" "$source_file"
chk "到达好友摊位摆摊" "com.alipay.antstall.user.shop.open" "$source_file"
chk "收摊前确认 close.pre" "com.alipay.antstall.user.shop.close.pre" "$source_file"
chk "执行收摊 close" "com.alipay.antstall.user.shop.close" "$source_file"
chk "好友摊位排行 rank.coin.donate" "com.alipay.antstall.rank.coin.donate" "$source_file"
chk "赶人确认 sendback.pre" "com.alipay.antstall.friend.shop.sendback.pre" "$source_file"
chk "赶人执行 sendback" "com.alipay.antstall.friend.shop.sendback" "$source_file"
chk "丢肥料动态拉取 dynamic.loss" "com.alipay.antstall.dynamic.loss" "$source_file"
chk "丢肥料执行 throwManure" "com.alipay.antstall.manure.throwManure" "$source_file"
chk "丢肥料不发送消息 sendMsg:false" "sendMsg:false" "$source_file"
chk "贴罚单找下一位 nextTicketFriend" "com.alipay.antstall.friend.nextTicketFriend" "$source_file"
chk "贴罚单执行 paste.ticket" "com.alipay.antstall.friend.paste.ticket" "$source_file"
chk "收肥料 queryManureInfo" "com.alipay.antstall.manure.queryManureInfo" "$source_file"
chk "收肥料 collectManure" "com.alipay.antstall.manure.collectManure" "$source_file"
chk_not "摆摊描述不再写未启用" "赶人/贴罚单/丢肥料会影响好友，未启用" "$source_file"

echo "[3/4] 隐私：移除 GitHub 用户名与仓库地址..."
chk_not "主源码无 omega1101" "omega1101" "$manager_file"
chk_not "主源码无更新检查 URL" "api.github.com/repos/omega1101/antforest" "$manager_file"
chk_not "头文件无版本检查声明" "afCheckLatestVersionWithCompletion" "$header_file"
chk_not "实现无版本检查方法" "afCheckLatestVersionWithCompletion" "$manager_file"
chk_not "扩展模块无 omega1101" "omega1101" "$source_file"

echo "[4/4] 面板说明更新..."
chk "蚂蚁新村说明提及加速产币" "领产速/加速产币奖励" "$source_file"
chk "新村摆摊说明提及收摊重摆" "自动收摊并到好友空摊位重摆" "$source_file"

if [ "$fail" -gt 0 ]; then
    echo "❌ v5.1.62 checks failed: $fail failed / $pass passed"
    exit 1
fi
echo "✅ v5.1.62 stall tasks/full actions/privacy checks passed ($pass checks)!"
exit 0
