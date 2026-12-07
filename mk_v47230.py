#!/usr/bin/env python3.11
# v4.7.23: 日志分级静默（按用户逐项确认）
#   收能量明细 → 全部保留
#   框架流程   → 只留"本轮扫描完成"心跳，其余静默
#   汇总提示   → 全部保留
#   问题日志   → 只留严重问题(⚠️/全局熔断/保护账号安全/风控拦截/安全风险拦截)，普通超时失败静默
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC  = os.path.join(HERE, 'antforest/AntForestManager.m')
PREV = os.path.join(HERE, 'af_payload_v47220.b64')
OUT  = os.path.join(HERE, 'af_payload_v47230.b64')

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

# 插入点：recordStage 末尾 cleanStage 计算之后、addLog 之前（此处所有计数/进度逻辑已完成，return 只影响日志写出）
OLD = ('    if (self.logRecord) [self addLog:[NSString stringWithFormat:@"%@\\n%@", '
       'getCurrentDateTimeString(), cleanStage]];\n}')

FILTER = (
'    // v4.7.23: 日志分级静默——框架流程只留"本轮扫描完成"心跳，普通超时/失败静默。\n'
'    //  收能量明细、汇总提示(PK榜/保护罩/领奖签到/农场需手动)、各类 ⟳ 进度行(独立通道)全部保留。\n'
'    //  严重问题用精确关键词判定，避免"不再当天熔断"这类收敛提示被误伤。\n'
'    BOOL afSerious = ([cleanStage rangeOfString:@"⚠️"].location != NSNotFound) ||\n'
'                     ([cleanStage rangeOfString:@"全局熔断"].location != NSNotFound) ||\n'
'                     ([cleanStage rangeOfString:@"保护账号安全"].location != NSNotFound) ||\n'
'                     ([cleanStage rangeOfString:@"安全风险拦截"].location != NSNotFound) ||\n'
'                     ([cleanStage rangeOfString:@"风控拦截"].location != NSNotFound);\n'
'    if (!afSerious) {\n'
'        static NSArray *afSilentMarks = nil;\n'
'        static dispatch_once_t afSilentOnce;\n'
'        dispatch_once(&afSilentOnce, ^{\n'
'            afSilentMarks = @[@"本轮扫描开始", @"早间黄金时段", @"H5 Bridge 已就绪",\n'
'                              @"聚合调度：森林首页就绪", @"请求本人首页", @"请求全量好友排行榜",\n'
'                              @"请求神奇海洋好友列表", @"本人优先完成，开始好友扫描", @"本人账户已识别",\n'
'                              @"后台循环已启动", @"步数模拟",\n'
'                              // 普通超时/失败（自动重试类，非严重）\n'
'                              @"复活回包超时，尝试下一位", @"浇水 · 收取回包超时",\n'
'                              @"重新获取凭据重试", @"候选好友气泡查询超时或无气泡",\n'
'                              @"非好友/清理失败"];\n'
'        });\n'
'        for (NSString *mk in afSilentMarks) {\n'
'            if ([cleanStage rangeOfString:mk].location != NSNotFound) return;\n'
'        }\n'
'    }\n'
)
NEW = FILTER + OLD
RULE = ['antforest/AntForestManager.m', 'V4723-01-log-level-silence', OLD, NEW]

# ---------- 端到端重放验证 ----------
def replay(rules):
    files = {}
    def get(f):
        if f not in files: files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
        return files[f]
    for f, name, old, new in rules:
        txt = get(f)
        if new in txt:
            continue
        c = txt.count(old)
        if c != 1:
            print(f'ANCHOR FAIL {name}: count={c}', file=sys.stderr)
            sys.exit(1)
        files[f] = txt.replace(old, new, 1)
    return files

files = replay(prev + [RULE])
src = files['antforest/AntForestManager.m']

# 语法自检：过滤块括号平衡
i = src.index('    // v4.7.23: 日志分级静默')
j = src.index('    if (self.logRecord) [self addLog:', i)
seg = src[i:j]
assert seg.count('{') == seg.count('}'), f'brace mismatch {seg.count("{")}/{seg.count("}")}'
assert seg.count('(') == seg.count(')'), 'paren mismatch'

# 关键日志保留/静默判定（用过滤关键词模拟）
serious_kw = ['⚠️', '全局熔断', '保护账号安全', '安全风险拦截', '风控拦截']
silent_kw = ['本轮扫描开始', '早间黄金时段', 'H5 Bridge 已就绪', '聚合调度：森林首页就绪',
             '请求本人首页', '请求全量好友排行榜', '请求神奇海洋好友列表',
             '本人优先完成，开始好友扫描', '本人账户已识别', '后台循环已启动', '步数模拟',
             '复活回包超时，尝试下一位', '浇水 · 收取回包超时', '重新获取凭据重试',
             '候选好友气泡查询超时或无气泡', '非好友/清理失败']

def verdict(line):
    if any(k in line for k in serious_kw): return '保留(严重)'
    if any(k in line for k in silent_kw): return '静默'
    return '保留'

tests = [
    ('本轮扫描完成', '保留'),
    ('🛡️ 本轮保护罩跳过 17 位好友（不可收）', '保留'),
    ('成功收取自己能量：1 g（今日累计 2331 g）', '保留'),
    ('收取好友“*东”的能量球（19g）', '保留'),
    ('发现赠能/巡护能量（66g，ID：5207221183）并自动收取', '保留'),
    ('⚡️ 蹲点秒收：好友“韩迈阅”的等待能量球已到点成熟', '保留'),
    ('PK榜收取 · 本周队伍 100 位，本轮全量 100 位', '保留'),
    ('领奖励：检测到今日尚未签到，优先执行能量签到', '保留'),
    ('芭芭农场：“逛一逛番茄小说”需在界面手动完成（服务端要求真实操作，已跳过）', '保留'),
    ('⟳[海洋] 任务 39/39（100%） · 清理 5/20位', '保留(独立通道)'),
    ('本轮扫描开始', '静默'),
    ('森林首页 H5 Bridge 已就绪', '静默'),
    ('聚合调度：森林首页就绪，已按 2.5~4.5 秒随机错峰拉起可用玩法', '静默'),
    ('请求本人首页（含赠能）', '静默'),
    ('步数模拟 · 真实 751 步 → 模拟 99999 步', '静默'),
    ('后台循环已启动（60 分钟）', '静默'),
    ('浇水 · 收取回包超时，重新获取好友凭据后重试', '静默'),
    ('复活 · 帮助好友“X”复活回包超时，尝试下一位', '静默'),
    ('神奇海洋：连续 4 位好友非好友/清理失败，本轮停止（下一轮扫描自动重试，不再当天熔断）', '静默'),
    ('⚠️ 扩展模块自检：1/15 项异常', '保留(严重)'),
    ('⚠️ 警告 · 连续检测到风控拦截，已触发全局安全熔断（今日所有自动化暂停，保护账号安全）', '保留(严重)'),
    ('神奇海洋：精确码命中服务端安全风险拦截，已触发全局熔断（今日所有自动化暂停，保护账号安全）', '保留(严重)'),
]
print('=== 日志分级判定 ===')
fail = 0
for line, want in tests:
    got = verdict(line)
    ok = got == want or (want == '保留(独立通道)' and got.startswith('保留'))
    print(('OK  ' if ok else 'FAIL'), f'[{got:10}] {line[:52]}')
    if not ok: fail += 1
if fail:
    print(f'{fail} tests failed', file=sys.stderr); sys.exit(1)

payload = prev + [RULE]
blob = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'\nOK: {OUT} rules={len(payload)} (prev={len(prev)} + 1)')
