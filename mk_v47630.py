import base64, gzip, json

BASE = 'af_payload_v47620.b64'
OUT = 'af_payload_v47630.b64'
EF = 'antforest/AntForestExtModules.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]
# 先把历史 payload 全部重放到内存
for f, name, old, new in rules:
    t = read(f)
    if new in t: continue
    if t.count(old) == 1:
        mem[f] = t.replace(old, new, 1)

def add(name, f, old, new):
    t = read(f)
    assert new not in t, name + ': new 已存在，跳过'
    n = t.count(old)
    assert n == 1, name + ': anchor 命中 %d 次(应为1)' % n
    rules.append([f, name, old, new])
    mem[f] = t.replace(old, new, 1)
    print('OK', name)

# ---- R1: 公益捐赠(捐蛋/捐步)结果独立成行 + 每天每状态节流 ----
o1 = '''            if (claim > 0 && !hardFail) {
                NSString *tag = charity ? @"公益捐赠成功" : (orchard ? @"果园领奖成功" : @"扩展领奖");
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"✅ %@·%@（%@）", tag, AFExtTitle(mid), detail]];
            } else if (hardFail) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 动作链未完成（%@）", AFExtTitle(mid), detail]];
            } else if (!benignMemo && act == 0 && claim == 0) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 本轮无动作（%@）", AFExtTitle(mid), detail]];
            }'''

n1 = '''            // v4.7.63: 公益捐赠(捐蛋/捐步)结果独立成行 + 每天每状态节流一次。
            //   此前成功走"✅ 公益捐赠成功·"会被 recordStage(④ 扩展领奖归类)合并进 ⟳[扩展领奖] 行，
            //   用户看不到独立日志；未成功状态(今日已捐/无可捐/步数不足)则完全静默，无法判断成败。
            //   新前缀 🎗️/⏭/⏳ 不在 afClaimCategoryForStage 与 eventMarks 中，会独立成行输出。
            if (charity) {
                NSString *afCharName = [mid isEqualToString:@"eggsdonate"] ? @"捐蛋" : @"捐步";
                NSString *afState = nil;
                NSString *afLine = nil;
                if (claim > 0 && !hardFail) {
                    afState = @"ok";
                    afLine = [NSString stringWithFormat:@"🎗️ %@成功·今日已捐出（%@）", afCharName, detail];
                } else if (hardFail) {
                    afState = @"err";
                    afLine = [NSString stringWithFormat:@"⚠️ %@异常·动作链未完成（%@）", afCharName, detail];
                } else if (benignMemo) {
                    afState = @"done";
                    afLine = [NSString stringWithFormat:@"⏭ %@·今日已捐过（每天1次，跨天恢复）", afCharName];
                } else if ([memo rangeOfString:@"无可捐"].location != NSNotFound ||
                           [memo rangeOfString:@"steps=0"].location != NSNotFound ||
                           [memo rangeOfString:@"未达标"].location != NSNotFound ||
                           [memo rangeOfString:@"未确认成功"].location != NSNotFound) {
                    afState = @"wait";
                    NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，午后自动捐" : @"无可捐活动";
                    afLine = [NSString stringWithFormat:@"⏳ %@·今日暂未捐出（%@）", afCharName, afWhy];
                }
                if (afState && afLine) {
                    NSUserDefaults *afCD = NSUserDefaults.standardUserDefaults;
                    NSString *afCK = [NSString stringWithFormat:@"afcharitylog_%@_%@_%@", mid, afState, getCurrentDateString()];
                    if (![afCD boolForKey:afCK]) {
                        [afCD setBool:YES forKey:afCK];
                        [afCD synchronize];
                        [[AntForestManager sharedInstance] recordStage:afLine];
                    }
                }
            } else if (claim > 0 && !hardFail) {
                NSString *tag = orchard ? @"果园领奖成功" : @"扩展领奖";
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"✅ %@·%@（%@）", tag, AFExtTitle(mid), detail]];
            } else if (hardFail) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 动作链未完成（%@）", AFExtTitle(mid), detail]];
            } else if (!benignMemo && act == 0 && claim == 0) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 本轮无动作（%@）", AFExtTitle(mid), detail]];
            }'''

add('V4763-01-charity-result-log-throttled', EF, o1, n1)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
