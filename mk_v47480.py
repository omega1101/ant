# -*- coding: utf-8 -*-
"""v4.7.48 payload 生成器 — 海洋分母误判 + 农场探测日志刷屏
问题1：速览区海洋显示 "任务 44/11（100%）" 被归到"已完成"不显示，但用户反馈海洋任务没全完成。
  根因：海洋分母只在 shouldStartLoop 那轮"规划 N 项待完成"写入(11)，后续多轮累计做了 44 项，
  分母没更新 → done(44)>total(11) → MIN(100, 44*100/11)=100% → 速览判定含"（100%）"即已完成。
  与农场 v4.7.45 同类问题，海洋遗漏。修复：每轮用"当天已完成海洋数 + 当前队列海洋待办数"动态写入分母，
  放在规划日志之后覆盖其较小值。
问题2：芭芭农场"探测到 N 个任务，正在解析列表..."每轮刷屏（日志 14:14~14:15 连续 8 条）。
  静默清单无此项。修复：把"探测到...正在解析列表"加入静默清单（农场/海洋同格式，一并静默）。
基于 af_payload_v47470.b64（271 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47470.b64'
OUT = 'af_payload_v47480.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

mem = {}
def read(f):
    if f not in mem: mem[f] = open(f, encoding='utf-8').read()
    return mem[f]
hf = []
for f, name, old, new in rules:
    t = read(f)
    if new in t: continue
    n = t.count(old)
    if n != 1: hf.append(name + ': count=' + str(n)); continue
    mem[f] = t.replace(old, new, 1)
if hf:
    print('历史规则重放异常:', hf[:10]); sys.exit(1)
print('历史 271 条重放到内存完成')

# ---------- 1. 海洋分母每轮动态写入（放在规划日志之后，覆盖其较小值）----------
add('V4748-01-ocean-total-dynamic', 'antforest/AntForestManager.m',
'''        if (shouldStartLoop) {
            [self recordStage:[NSString stringWithFormat:@"神奇海洋：规划 %lu 项待完成与领拼图操作", (unsigned long)tasksToQueue.count]];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(400 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                [self executeNextVitalityTask];
            });
        }
    } @catch (NSException *e) {''',
'''        if (shouldStartLoop) {
            [self recordStage:[NSString stringWithFormat:@"神奇海洋：规划 %lu 项待完成与领拼图操作", (unsigned long)tasksToQueue.count]];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(400 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                [self executeNextVitalityTask];
            });
        }
        // v4.7.48: 海洋分母每轮动态写入——旧逻辑只在 shouldStartLoop 那轮发"规划N项"时记分母，
        //   后续多轮累计做了更多任务(如 44)但分母停在第一轮的 11，导致 44/11 被算成 100%、
        //   速览区误判为"已完成"而不显示。这里每轮用"当天已完成海洋数 + 当前队列海洋待办数"
        //   覆盖分母，放在规划日志之后确保覆盖其较小值；拉黑/需手动任务不入队也不计完成，天然排除。
        {
            NSString *afODay = getCurrentDateString();
            NSUserDefaults *afOD = NSUserDefaults.standardUserDefaults;
            NSInteger afODone = [[afOD objectForKey:[NSString stringWithFormat:@"afp_claimcat_海洋_%@", afODay]] integerValue];
            NSInteger afOPending = 0;
            @synchronized (self) {
                for (NSDictionary *afOQ in (vitalityTaskQueue ?: @[])) {
                    if ([[afOQ[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) afOPending++;
                }
            }
            for (NSDictionary *afOT in tasksToQueue) {
                if ([[afOT[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) afOPending++;
            }
            NSInteger afOTotal = afODone + afOPending;
            if (afOTotal > 0) [afOD setInteger:afOTotal forKey:[NSString stringWithFormat:@"afp_total_海洋_%@", afODay]];
        }
    } @catch (NSException *e) {''')

# ---------- 2. 探测日志静默（农场/海洋"探测到N个任务，正在解析列表"）----------
add('V4748-02-probe-log-silent', 'antforest/AntForestManager.m',
'''            afSilentMarks = @[@"请求本人首页", @"请求全量好友排行榜",
                              @"请求神奇海洋好友列表", @"本人优先完成，开始好友扫描", @"本人账户已识别",
                              @"后台循环已启动", @"步数模拟",''',
'''            afSilentMarks = @[@"请求本人首页", @"请求全量好友排行榜",
                              @"请求神奇海洋好友列表", @"本人优先完成，开始好友扫描", @"本人账户已识别",
                              @"后台循环已启动", @"步数模拟",
                              // v4.7.48: "探测到N个任务，正在解析列表"是扫描过程噪声（农场/海洋每轮多条刷屏），
                              //   真实任务数由"规划N项"与动态分母负责，这类探测提示无操作价值，静默。
                              @"个任务，正在解析列表",''')

fail = []
for f, name, old, new in NEW:
    t = read(f)
    if new in t:
        print(name + ': new 已存在'); continue
    n = t.count(old)
    if n != 1:
        fail.append(name + ': anchor count=' + str(n)); continue
    mem[f] = t.replace(old, new, 1)
if fail:
    for m in fail: print('::ERROR::' + m)
    sys.exit(1)

all_rules = rules + NEW
payload = base64.b64encode(gzip.compress(json.dumps(all_rules, ensure_ascii=False).encode('utf-8'))).decode('utf-8')
open(OUT, 'w', encoding='utf-8').write(payload)
print('规则总数:', len(all_rules), '(历史', len(rules), '+ 新增', len(NEW), ')')
print('已写出', OUT, '字节数', len(payload))
