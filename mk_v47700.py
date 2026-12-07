# -*- coding: utf-8 -*-
"""
v4.7.70 payload 生成脚本
修复捐步 DK 去重时区口径：原 new Date().toISOString() 是 UTC，
北京时间 00:00~08:00 仍是前一天，导致凌晨捐步后当天(北京日)去重失效、
可能重复发一次捐步包。改用 UTC+8 北京时间日期，与捐蛋 v4.7.64 口径对齐。

刻意保留 __afeg_v474_walk_ key 前缀不升级：
  捐步 DK 只在 exchange 明确成功后写入(不像捐蛋 v4.7.4 有"失败回包误写"历史)，
  旧标记可信；升级 key 反而让今天已捐用户的标记失效后多一次无谓发包(服务端会拦)。
基于 af_payload_v47690.b64 追加规则。
"""
import base64, gzip, json

SRC = 'af_payload_v47690.b64'
DST = 'af_payload_v47700.b64'

objs = json.loads(gzip.decompress(base64.b64decode(open(SRC, encoding='utf-8').read().strip())).decode('utf-8'))
print('baseline rules:', len(objs))

EXT = 'antforest/AntForestExtModules.m'
rules = []

def add(f, name, old, new):
    rules.append([f, name, old, new])

# R1: 捐步 DK 由 UTC 改北京时间（保留 key 前缀）
add(EXT, 'v4770-walkdonate-dk-beijing-time',
'''        //   ④CLAIM 改为"捐赠成功后+1"（旧版发包即+1，虚报领奖数）。
        return @"var DK='__afeg_v474_walk_'+new Date().toISOString().slice(0,10);"''',
'''        //   ④CLAIM 改为"捐赠成功后+1"（旧版发包即+1，虚报领奖数）。
        // v4.7.70: DK 日期对齐捐蛋口径——原 toISOString() 是 UTC，北京时间 00:00~08:00 仍是前一天，
        //   导致凌晨捐步后当天(北京日)去重失效、可能重复发一次捐步包；改用 UTC+8 北京时间日期。
        //   刻意保留 v474 key 前缀：捐步 DK 只在 exchange 明确成功后写入(无捐蛋式失败误写历史)，旧标记可信；
        //   升级 key 反而让今天已捐用户的标记失效后多一次无谓发包(服务端会拦)，故不升级。
        return @"var DK='__afeg_v474_walk_'+new Date(Date.now()+8*3600*1000).toISOString().slice(0,10);"''')

print('new rules:', len(rules))
objs.extend(rules)

out = gzip.compress(json.dumps(objs, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
open(DST, 'wb').write(base64.b64encode(out))
print('wrote', DST, 'total rules', len(objs), 'b64 bytes', len(base64.b64encode(out)))
