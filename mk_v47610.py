import base64, gzip, json

BASE = 'af_payload_v47600.b64'
OUT  = 'af_payload_v47610.b64'
MF   = 'antforest/AntForestManager.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]

# 重放 BASE(v4.7.60) 全部规则到内存
for f, name, old, new in rules:
    t = read(f)
    if new in t:
        continue
    if t.count(old) == 1:
        mem[f] = t.replace(old, new, 1)

def add(name, f, old, new):
    t = read(f)
    if new in t:
        print('SKIP(already landed):', name)
        return
    n = t.count(old)
    if n != 1:
        raise SystemExit('FAIL %s : anchor count=%d' % (name, n))
    mem[f] = t.replace(old, new, 1)
    rules.append([f, name, old, new])
    print('OK:', name)

# ============ R1: 三条浇水过程日志加入静默合并清单 ============
o1 = '''                          @"回包超时，尝试下一位", @"未完成：", @"达支付宝官方上限", @"已达 6/6 上限"];'''
n1 = '''                          @"回包超时，尝试下一位", @"未完成：", @"达支付宝官方上限", @"已达 6/6 上限",
                          // v4.7.61: 自动浇水逐好友过程日志并入 ⟳[浇水] 进度行，不再每条刷屏
                          @"已获取好友主页凭据", @"已通过浇水限额校验", @"：本次完成",
                          @"浇水 · 已请求刷新好友列表", @"浇水 · 好友列表刷新完成"];'''
add('V4761-01-water-merge-marks', MF, o1, n1)

# ============ R2: 浇水进度行写入 X/N（已处理好友/总好友） ============
o2 = '''        if (isEvent) {
            if ([eventCat isEqualToString:@"海洋"]) [self afRecordOceanCleanFromStage:stage];  // 提取清理进度
            NSInteger done = [[d objectForKey:[NSString stringWithFormat:@"afp_claimcat_%@_%@", eventCat, dayKey]] integerValue];
            NSInteger total = [[d objectForKey:[NSString stringWithFormat:@"afp_total_%@_%@", eventCat, dayKey]] integerValue];'''
n2 = '''        if (isEvent) {
            if ([eventCat isEqualToString:@"海洋"]) [self afRecordOceanCleanFromStage:stage];  // 提取清理进度
            // v4.7.61: 自动浇水按"已处理好友/总好友"实时写进度，让 ⟳[浇水] 显示 X/N（百分比）完成进度，
            //   与海洋/农场进度行一致；waterQueueIndex/waterQueue 为文件级静态变量，定义在本方法之前。
            if ([eventCat isEqualToString:@"浇水"] && waterQueue.count > 0) {
                NSString *afWTotalKey = [NSString stringWithFormat:@"afp_total_浇水_%@", dayKey];
                NSString *afWDoneKey = [NSString stringWithFormat:@"afp_claimcat_浇水_%@", dayKey];
                NSInteger afWTotal = (NSInteger)waterQueue.count;
                NSInteger afWDone = (NSInteger)waterQueueIndex;
                if (afWDone > afWTotal) afWDone = afWTotal;
                [d setInteger:afWTotal forKey:afWTotalKey];
                if (afWDone > [[d objectForKey:afWDoneKey] integerValue]) [d setInteger:afWDone forKey:afWDoneKey];
            }
            NSInteger done = [[d objectForKey:[NSString stringWithFormat:@"afp_claimcat_%@_%@", eventCat, dayKey]] integerValue];
            NSInteger total = [[d objectForKey:[NSString stringWithFormat:@"afp_total_%@_%@", eventCat, dayKey]] integerValue];'''
add('V4761-02-water-progress-xn', MF, o2, n2)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
