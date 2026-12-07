import base64, gzip, json

BASE = 'af_payload_v47650.b64'
OUT = 'af_payload_v47660.b64'
MF = 'antforest/AntForestManager.m'
EF = 'antforest/AntForestExtModules.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]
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

# ---- R1: 海洋清理——一次性迁移，清除旧版当天残留的停止标志 ----
# 根因: v4.7.50~v4.7.64 收敛即停会把 oceanProbeStoppedDate=今天 + oceanLimitReachedToday=YES
#       写进 NSUserDefaults，按天持久化、只在跨天清零。用户白天升级到 v4.7.65 后，
#       oceanCleanedDate 已是今天→跨天重置不触发→残留标志把新逻辑一进门就 return，
#       导致"仅观测"日志能打出来但清理动作永远发不出去。
# 修复: 用一次性迁移 key，升级后首次进入海洋清理时清掉这两个残留标志，
#       之后照常按"清满20次/服务端无垃圾/风控"真实信号停止。
o1 = '''-(void)scanOceanForFriends:(NSArray<NSString *> *)friendIds {
    if (!self.enableCleanOcean || !friendIds.count) return;'''
n1 = '''-(void)scanOceanForFriends:(NSArray<NSString *> *)friendIds {
    if (!self.enableCleanOcean || !friendIds.count) return;
    // v4.7.66: 一次性迁移——清除旧版(v4.7.50~v4.7.65)当天写入的海洋收敛残留标志。
    //   旧版"收敛即停"会写 oceanProbeStoppedDate=今天 + oceanLimitReachedToday=YES，
    //   按天持久化、只在跨天清零；用户白天升级时残留仍在，会把 v4.7.65 的新逻辑
    //   一进门就 return，导致"仅观测"日志能打出来却永不发包。此迁移只跑一次。
    NSUserDefaults *afMig = NSUserDefaults.standardUserDefaults;
    if (![afMig boolForKey:@"afOceanMigrated4766"]) {
        [afMig removeObjectForKey:@"oceanProbeStoppedDate"];
        [afMig removeObjectForKey:@"oceanLimitReachedToday"];
        [afMig setBool:YES forKey:@"afOceanMigrated4766"];
    }'''
add('V4766-01-ocean-residual-flag-migration', MF, o1, n1)

# ---- R2: 捐步额度 10 -> 30（对齐捐蛋 v4.7.54）----
# 根因: walkdonate 走默认 10 次上限，而检测包(queryWalkStep)在发包时就无条件扣额度，
#       步数没达标也扣。从凌晨开始每 2 分钟一轮，10 次额度约 00:20 就耗光，
#       中午步数达标真正该捐时 dayCount>=10 直接 return，永远发不出去。
o2 = 'NSInteger afDayCap = [mid isEqualToString:@"eggsdonate"] ? 30 : kAFExtMaxPerDay;'
n2 = 'NSInteger afDayCap = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30 : kAFExtMaxPerDay;'
add('V4766-02-walkdonate-daycap-30', EF, o2, n2)

# ---- R3: 捐步冷却 120s -> 30s（对齐捐蛋 v4.7.54）----
o3 = 'NSTimeInterval cd = [mid isEqualToString:@"eggsdonate"] ? 30.0 : kAFExtCooldown;'
n3 = 'NSTimeInterval cd = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30.0 : kAFExtCooldown;'
add('V4766-03-walkdonate-cooldown-30', EF, o3, n3)

# ---- R4: 捐步"步数未达标"退还本次额度（根治：查询包不再永久耗额度）----
# 落点在结果判定 wait 分支。步数未达标时，本次检测包已经在 L1103 无条件 +1，
# 这里把 walkdonate 的额度退回 1，使每轮自检查询不再净消耗额度，
# 保证步数达标那一刻一定有额度可用于真正捐赠。
o4 = '''                    afState = @"wait";
                    NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，达标后自动捐" : @"无可捐活动";'''
n4 = '''                    afState = @"wait";
                    // v4.7.66: 捐步"步数未达标"退还本次检测包额度——查询包不再永久耗额度，
                    //   保证步数达标那一刻一定有额度可捐（与捐蛋同源问题的根治）。
                    if ([mid isEqualToString:@"walkdonate"]) {
                        NSInteger afRefund = MAX(0, [self.dayCount[mid] integerValue] - 1);
                        self.dayCount[mid] = @(afRefund);
                        [self saveCounter:mid prefix:kAFExtDayPrefix value:afRefund];
                    }
                    NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，达标后自动捐" : @"无可捐活动";'''
add('V4766-04-walkdonate-refund-on-wait', EF, o4, n4)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
