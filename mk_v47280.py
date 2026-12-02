#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.28: 三项日志瑕疵修复 + 古树城市切换杭州
#   1) 扩展面板标题写死"15 项" -> 按 allModuleIds.count 动态显示（当前 21 项）
#   2) "✅ [扩展·第N项]" 累计流水号会超过模块总数，误读成"有 N 个模块"
#      -> 明确改成"✅ [扩展·今日领奖第N次]"（表达为当日领奖次数）
#   3) 签到状态判断日志同秒出现"尚未签到/已完成签到"互相矛盾
#      -> recordStage 开头统一静默这三种状态判断（签到成功结果仍并入进度行）
#   4) 古树保护城市 武汉420100 -> 杭州330100（注释/检测包/动作链 3 处 cityCode）
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47270.b64')
OUT  = os.path.join(HERE, 'af_payload_v47280.b64')
EXT  = 'antforest/AntForestExtModules.m'
MGR  = 'antforest/AntForestManager.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=EXT):
    rules.append([f, name, old, new])

# ---------- 1. 面板标题动态化 ----------
add('V4728-01-panel-title-dynamic',
'''    self.title = @"扩展模块（15 项）";''',
'''    self.title = [NSString stringWithFormat:@"扩展模块（%lu 项）", (unsigned long)[AntForestExtModules sharedInstance].allModuleIds.count];''')

# ---------- 2. 扩展领奖流水号表达清晰化 ----------
add('V4728-02-ext-claim-label',
'''        out = [NSString stringWithFormat:@"✅ [扩展·第%ld项] %@", (long)n, body];''',
'''        out = [NSString stringWithFormat:@"✅ [扩展·今日领奖第%ld次] %@", (long)n, body];''',
f=MGR)

# ---------- 3. 签到状态判断日志静默（同秒矛盾）----------
add('V4728-03-sign-decision-silence',
'''- (void)recordStage:(NSString *)stage {
    if (!stage.length) return;''',
'''- (void)recordStage:(NSString *)stage {
    if (!stage.length) return;
    // v4.7.28：签到状态判断（尚未签到/已完成签到/正在获取签到实体）由多个入口各自判断，
    //  同一轮会同秒输出互相矛盾的三条日志。这些属过程态、无操作价值，统一静默；
    //  真正的签到结果由"能量签到成功"并入 ⟳[领奖] 进度行体现，不影响成功提示。
    if ([stage rangeOfString:@"检测到今日尚未签到"].location != NSNotFound ||
        [stage rangeOfString:@"检测到今日已完成能量签到"].location != NSNotFound ||
        [stage rangeOfString:@"正在获取签到实体并执行每日签到"].location != NSNotFound) {
        return;
    }''',
f=MGR)

# ---------- 4. 古树城市 武汉420100 -> 杭州330100 ----------
add('V4728-04-tree-comment',
'''        // 古树保护（武汉420100）：首页→区县详情→项目详情→认养保护''',
'''        // 古树保护（杭州330100）：首页→区县详情→项目详情→认养保护''')

add('V4728-05-tree-requestdata',
'selectCityCode\\":\\"420100\\"',
'selectCityCode\\":\\"330100\\"')

add('V4728-06-tree-homepage',
"cityCode:'330100',selectCityCode:'420100',source:'antforesthome'",
"cityCode:'330100',selectCityCode:'330100',source:'antforesthome'")

add('V4728-07-tree-projectdetail',
"channel:'ONLINE',cityCode:'420100',source:'ancientreethome'",
"channel:'ONLINE',cityCode:'330100',source:'ancientreethome'")

add('V4728-08-tree-protect',
"ancientTreeProjectId:pid,cityCode:'420100',source:'ancientreethome'",
"ancientTreeProjectId:pid,cityCode:'330100',source:'ancientreethome'")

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

src = files[EXT]
mgr = files[MGR]
# 落地确认
assert '扩展模块（%lu 项）' in src, 'panel title 未动态化'
assert '@"扩展模块（15 项）"' not in src, '旧标题仍在'
assert '✅ [扩展·今日领奖第%ld次]' in mgr, '领奖标签未改'
assert '✅ [扩展·第%ld项]' not in mgr, '旧领奖标签仍在'
assert '@"检测到今日尚未签到"' in mgr, '签到静默未注入'
for m in ['antinsurance','merchant','greenfinance','town','youth','ancienttree']:
    assert f'@"{m}"' in src, f'{m} 未注入'
# 武汉码应全部清除（注释/检测包/动作链），杭州 330100 保留
assert '420100' not in src, f'仍有 420100 残留: {[l for l in src.splitlines() if "420100" in l]}'
print('三项日志修复 + 古树杭州330100 落地确认')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
