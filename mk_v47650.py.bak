import base64, gzip, json

BASE = 'af_payload_v47640.b64'
OUT = 'af_payload_v47650.b64'
MF = 'antforest/AntForestManager.m'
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

# ---- R1: 海洋清理——收敛信号降级为纯观测，去掉"数量收敛即停" ----
# 根因: v4.7.50 用"好友总数(恒定)+今日已清理数 连续2轮不变"判定收敛并彻底停发,
#       但好友还有垃圾却没轮到时这两个数也不变 -> 误判"没得清了" -> "帮好友清理垃圾"任务永远完不成。
# 修复: 收敛只记观测信号不再停发, 停止完全交给回包层的正确逻辑:
#       ① cleanRewardVOS 有奖励=真清到垃圾继续; ② 单个好友无垃圾=尝试下一位;
#       ③ canClearFriendSeaToday=false / CLEAN_TIMES_EXCEED / 今日帮满20位=达上限停; ④ 服务端风险码=熔断停。
o1 = '''if (markOceanRoundCandidates((NSInteger)friendIds.count, cleanedTodayCount)) {
        // v4.7.50: 收敛即停——好友少(如小号仅2位)时清理数到不了19阈值、好友清完又不触发连续失败熔断，
        //   旧逻辑只记信号不停发，导致每轮扫描都 queryOceanFriendList+cleanMyOcean 反复发包触发风控。
        //   候选与已清理数连续无变化说明今天确实没得清了，直接标记当天停止探测(跨天自动恢复)，
        //   并置清理熔断，彻底停掉海洋清理链路，避免继续无效请求。
        recordTaskDecision(@"海洋清理", @"收敛信号", @"候选与已清理数连续无变化，今日停止海洋探测清理(跨天恢复)");
        markOceanProbeStoppedToday();
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"oceanLimitReachedToday"];
        [self oceanStopWithReason:@"候选与已清理数连续无变化，今日海洋清理已收敛停止"];
        return;
    }'''
n1 = '''if (markOceanRoundCandidates((NSInteger)friendIds.count, cleanedTodayCount)) {
        // v4.7.65: 收敛信号降级为纯观测——不再据此停发清理链路。
        //   旧逻辑(v4.7.50)用"好友总数(恒定100)+今日已清理数 连续2轮不变"判定收敛并彻底停发,
        //   但好友还有垃圾却没轮到时这两个数同样不变 -> 误判"没得清了", 导致"帮好友清理垃圾"任务永远完不成。
        //   是否该停只由回包层的真实信号决定: 清到垃圾继续 / 单个好友无垃圾尝试下一位 /
        //   达20次上限停 / 服务端风险拦截停。数量收敛仅作诊断记录, 不再干预执行。
        recordTaskDecision(@"海洋清理", @"收敛信号", @"候选与已清理数连续无变化(仅观测,继续按好友实际垃圾清理)");
    }'''
add('V4765-01-ocean-convergence-observe-only', MF, o1, n1)

# ---- R2: 海洋自动清理上限 19 -> 20（用户要求清满20次才停，不再留1次手动）----
o2 = 'static const NSInteger kOceanAutoCleanLimit = 19;'
n2 = '''// v4.7.65: 自动清理上限 19->20 —— 服务端每日上限即20次，不再刻意留1次手动,
    //   清满20次才停，避免"帮好友清理垃圾"任务因自动停在19而差1次完不成。
    static const NSInteger kOceanAutoCleanLimit = 20;'''
add('V4765-02-ocean-limit-19-to-20', MF, o2, n2)

# ---- R3: 规划日志文案 /19 -> /20，去掉"留1次手动领奖" ----
o3 = '今日已自动帮 %lu/19 位好友清理（留1次手动领奖），已规划 %lu 位候选好友（安全随机间隔）'
n3 = '今日已自动帮 %lu/20 位好友清理，已规划 %lu 位候选好友（安全随机间隔）'
add('V4765-03-ocean-plan-log-20', MF, o3, n3)

# ---- R4: 帮满日志文案（两处，分别用独特上下文）----
# 第一处: oceanSendNext 里的 (long)kOceanAutoCleanLimit
o4a = '''        [self recordStage:[NSString stringWithFormat:@"神奇海洋：今日已自动帮满 %ld 位好友清理（留1次手动领奖），已达自动上限", (long)kOceanAutoCleanLimit]];
        oceanRunning = NO;'''
n4a = '''        [self recordStage:[NSString stringWithFormat:@"神奇海洋：今日已自动帮满 %ld 位好友清理，已达自动上限", (long)kOceanAutoCleanLimit]];
        oceanRunning = NO;'''
add('V4765-04a-ocean-full-log-20-sendNext', MF, o4a, n4a)

# 第二处: 后跟 oceanStopWithReason 的那处
o4b = '''@"神奇海洋：今日已自动帮满 %ld 位好友清理（留1次手动领奖），已达自动上限", (long)kOceanAutoCleanLimit]];
                            [self oceanStopWithReason:nil];'''
n4b = '''@"神奇海洋：今日已自动帮满 %ld 位好友清理，已达自动上限", (long)kOceanAutoCleanLimit]];
                            [self oceanStopWithReason:nil];'''
add('V4765-04b-ocean-full-log-20-scan', MF, o4b, n4b)

# ---- R5: 捐步文案 "午后自动捐" -> "步数达标后自动捐"（实际逻辑无时段限制，只是文案误导）----
o5 = 'NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，午后自动捐" : @"无可捐活动";'
n5 = 'NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，达标后自动捐" : @"无可捐活动";'
add('V4765-05-walkdonate-tip-text', EF, o5, n5)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
