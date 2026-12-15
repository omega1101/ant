#!/bin/sh
# v5.1.67 回归：农场/海洋/乐园当日无可自动完成任务时进度行终态化，速览区不再挂待办
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
P="$ROOT/PortEntry.m"
chk() { if ! grep -Fq "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

chk "$M" 'afp_farm_srv_settled_%@' '农场收尾状态键定义'
chk "$M" 'BOOL afSettled67 = (tasks.count == 0) && afQueueEmpty67 && (afRemain67 <= 2);' '农场收尾判定：无新任务/队列空/仅剩≤2尾数'
chk "$M" 'head = [head stringByAppendingString:@" · 今日可自动完成项已处理完"];' '农场进度行追加终态文案'
chk "$M" 'if (oTotal > 0 && (oDone + oSkip) >= oTotal) taskHead = [taskHead stringByAppendingString:@" · 今日可自动完成项已处理完"];' '海洋进度行终态判定'
chk "$M" 'if (afLyManual59 > 0 && (afLyDone4824 + afLyManual59) >= afLyParsed4818)' '乐园进度行终态判定'
chk "$P" 'if (!full && [line rangeOfString:@"今日可自动完成项已处理完"].location != NSNotFound) full = YES;' '速览区识别终态行归入已完成'
echo "ALL PASS v5167"
