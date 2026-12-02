#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.36: 真正修复"排行榜跨天显示昨天数据"（v4.7.35 未生效的根因）
#   真因: PortEntry.m 的 initializeManager() 在 App 启动早期跑，其跨天分支
#         [defaults setObject:today forKey:@"todayCollectedEnergyDate"] 抢先把
#         日期写成今天，却漏清 afFriendCollectRankToday/afPkFriendCollectRankToday。
#         之后 checkAndResetTodayEnergyIfNeeded 一见日期=今天就直接跳过，
#         榜单残留昨天的 1788g 一直留着 —— 所以 v4.7.35 在 loadRank 里补的清零失效。
#   修复: 在 initializeManager 跨天分支补清两个榜单 key（与 checkAndReset 保持一致）。
#   v4.7.35 的两处（loadRank 清零 + 回前台重载）保留作双保险，幂等不冲突。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47350.b64')
OUT  = os.path.join(HERE, 'af_payload_v47360.b64')
PE   = 'PortEntry.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=PE):
    rules.append([f, name, old, new])

# initializeManager 跨天分支：写日期前补清两个榜单 key
add('V4736-01-init-crossday-clear-rank',
'''    } else {
        manager.todayCollectedEnergy = 0;
        [defaults setInteger:0 forKey:@"todayCollectedEnergy"];
        [defaults setObject:today forKey:@"todayCollectedEnergyDate"];
        [defaults synchronize];
    }
    manager.enableAutoCollect = [defaults boolForKey:@"enableAutoCollect"];''',
'''    } else {
        manager.todayCollectedEnergy = 0;
        [defaults setInteger:0 forKey:@"todayCollectedEnergy"];
        [defaults setObject:today forKey:@"todayCollectedEnergyDate"];
        // v4.7.36: 此处曾只写日期、漏清榜单键，导致后续 checkAndReset 误判"已跨天"跳过，
        //          排行榜一直显示昨天的残留数据。补清，与 checkAndResetTodayEnergyIfNeeded 保持一致。
        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults synchronize];
    }
    manager.enableAutoCollect = [defaults boolForKey:@"enableAutoCollect"];''')

# ---------- 端到端重放 ----------
allrules = prev + rules
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in allrules:
    txt = get(f)
    if new in txt:
        skipped += 1
        continue
    c = txt.count(old)
    if c != 1:
        print(f'ANCHOR FAIL {name} count={c}', file=sys.stderr)
        sys.exit(1)
    files[f] = txt.replace(old, new, 1)
    applied += 1
print(f'端到端重放 OK: applied={applied} skipped={skipped} total={len(allrules)}')

pe = files[PE]
assert 'v4.7.36: 此处曾只写日期' in pe, 'V4736-01 注释未落地'
# 确认两处 remove 都在（initializeManager 的 + checkAndReset 的 + 之前的）
assert pe.count('removeObjectForKey:@"afFriendCollectRankToday"') >= 1, '榜单清理未落地'
for ln in pe.splitlines():
    if 'v4.7.36' in ln or 'removeObjectForKey:@"afFriendCollectRank' in ln:
        if ln.count('[') != ln.count(']'):
            print(f'BRACKET FAIL: {ln}', file=sys.stderr); sys.exit(1)
print('V4736-01 落地确认 OK，方括号平衡 OK')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
