# -*- coding: utf-8 -*-
"""
v4.7.71 payload 生成脚本
海洋清理"手动+自动合并统计"：
- 服务端回包 todayCleanCount 是"今日帮好友清理总数"(含用户手动+插件自动)，是唯一权威合并数据源。
- 在回包层捕获它，取 max 写回进度数据源 afp_ocean_clean_<date>，使速览 ⟳[海洋] 的"清理 X/20位"显示合并数。
- 数字增长时记一条独立日志展现"自动 A + 手动 B = 今日 X/20 位"完整完成数；
  文案刻意避开 eventMarks 关键词(今日帮 / 好友“ / 服务端确认今日清理 / 已达上限)，确保不被合并静默、日志里独立可见。
基于 af_payload_v47700.b64 追加规则。
"""
import base64, gzip, json

SRC = 'af_payload_v47700.b64'
DST = 'af_payload_v47710.b64'

objs = json.loads(gzip.decompress(base64.b64decode(open(SRC, encoding='utf-8').read().strip())).decode('utf-8'))
print('baseline rules:', len(objs))

MANAGER = 'antforest/AntForestManager.m'
rules = []

def add(f, name, old, new):
    rules.append([f, name, old, new])

# R1: 回包层捕获服务端今日清理总数 -> 合并统计进度源 + 独立完成数日志
add(MANAGER, 'v4771-ocean-merge-manual-auto-clean-count',
'''            if (resData && isOceanCleanResp) {
                NSNumber *canClearToday = resData[@"canClearFriendSeaToday"];''',
'''            if (resData && isOceanCleanResp) {
                // v4.7.71: 合并统计——服务端 todayCleanCount 是"今日帮好友清理总数"(含用户手动+插件自动)，
                //   是唯一能拿到手动次数的权威数据源。取 max 写回进度源 afp_ocean_clean_<date>，
                //   使速览 ⟳[海洋] 的"清理 X/20位"显示合并数；数字增长时记一条独立日志展现完整完成数。
                //   文案刻意避开 eventMarks(今日帮 / 好友“ / 服务端确认今日清理 / 已达上限)，确保不被合并静默。
                NSInteger afTodayCleanAll = [resData[@"todayCleanCount"] integerValue] ?: [resData[@"cleanedCount"] integerValue] ?: [resData[@"todayCleanedCount"] integerValue] ?: [dict[@"todayCleanCount"] integerValue];
                if (afTodayCleanAll > 0) {
                    NSUserDefaults *afOceanD = NSUserDefaults.standardUserDefaults;
                    NSString *afOceanCleanKey = [NSString stringWithFormat:@"afp_ocean_clean_%@", getCurrentDateString()];
                    NSInteger afOceanPrev = [[afOceanD objectForKey:afOceanCleanKey] integerValue];
                    if (afTodayCleanAll > afOceanPrev) {
                        [afOceanD setInteger:afTodayCleanAll forKey:afOceanCleanKey];
                        NSArray *afAutoArr = [afOceanD arrayForKey:@"oceanCleanedFriendsToday"] ?: @[];
                        NSInteger afAutoN = (NSInteger)[[NSMutableSet setWithArray:afAutoArr] count];
                        NSInteger afManualN = afTodayCleanAll > afAutoN ? (afTodayCleanAll - afAutoN) : 0;
                        [self recordStage:[NSString stringWithFormat:@"🌊 今日海洋清理已完成 %ld/20 位（自动 %ld 位 · 手动 %ld 位）", (long)afTodayCleanAll, (long)afAutoN, (long)afManualN]];
                    }
                }
                NSNumber *canClearToday = resData[@"canClearFriendSeaToday"];''')

print('new rules:', len(rules))
objs.extend(rules)

out = gzip.compress(json.dumps(objs, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
open(DST, 'wb').write(base64.b64encode(out))
print('wrote', DST, 'total rules', len(objs), 'b64 bytes', len(base64.b64encode(out)))
