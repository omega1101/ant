import base64, gzip, json

BASE = 'af_payload_v47660.b64'
OUT = 'af_payload_v47670.b64'
MF = 'antforest/AntForestManager.m'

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

# ---- R1: 到账点统一按"实际到账能量"统计(赠能/巡护 + 已收克数) ----
# 根因: v4.7.38 在 wateringBubbles"发现"瞬间按满额 fullEnergy 预累加 afTodayGiftEnergy，
#       (a) 满额口径虚高(实际到账常被抢收只剩部分); (b) 去重集合 collectedWateringBids
#       是进程内 static，App 重启即清空，而 afTodayGiftEnergy 持久化跨重启保留 → 同一批
#       bid 重复累加。同理 v4.7.33 afMergeCollectLine 按 remainEnergy 满额累加"今日已收"。
# 修复: 统一改到到账点 recordCollectedEnergyFromResponse 记账——此处按实际到账 energy 累加，
#       且已有 recordedCollectedBubbles 去重(按 respId/bid/energy，超限淘汰1/4而非清空)，
#       同一笔到账只记一次，从根本上杜绝虚高与重复。
o1 = '''        BOOL isSelf = [userId isEqualToString:self.myUserId] || isAnimalEnergy;
        NSString *source = @"自己";'''
n1 = '''        BOOL isSelf = [userId isEqualToString:self.myUserId] || isAnimalEnergy;
        // v4.7.67: 赠能/巡护 + 已收克数统一改为"到账后按实际能量"统计。本方法已用
        //   recordedCollectedBubbles 去重(按 respId/bid/energy，超限淘汰1/4而非清空)，
        //   同一笔到账只记一次——取代 v4.7.38 的"发现即满额累加"(虚高且重启后重复)。
        NSUserDefaults *afArrivalD = NSUserDefaults.standardUserDefaults;
        NSString *afDayKey67 = getCurrentDateString();
        NSString *afGiftKey67 = [NSString stringWithFormat:@"afp_collect_gram_%@", afDayKey67];
        [afArrivalD setInteger:([afArrivalD integerForKey:afGiftKey67] + energy.integerValue) forKey:afGiftKey67];
        if (isSelf && energy.integerValue > 0) {
            [afArrivalD setInteger:([afArrivalD integerForKey:@"afTodayGiftEnergy"] + energy.integerValue) forKey:@"afTodayGiftEnergy"];
        }
        NSString *source = @"自己";'''
add('V4767-01-actual-arrival-stats', MF, o1, n1)

# ---- R2: 移除 wateringBubbles 发现时的满额预累加 ----
o2 = '''                                // v4.7.38: 赠能/巡护能量单独累计，供好友榜单列展示（不改好友榜归属）
                                NSInteger afGiftG = [fullEnergy integerValue];
                                if (afGiftG > 0 && afGiftG <= 2000) {
                                    NSUserDefaults *afGD = NSUserDefaults.standardUserDefaults;
                                    [afGD setInteger:([afGD integerForKey:@"afTodayGiftEnergy"] + afGiftG) forKey:@"afTodayGiftEnergy"];
                                    [afGD synchronize];
                                }'''
n2 = '''                                // v4.7.67: 赠能/巡护统计已迁移到到账点按实际能量累加(见 recordCollectedEnergyFromResponse)，
                                //   此处不再按满额预累加——满额虚高，且 collectedWateringBids 为进程内静态集合，
                                //   App 重启后清空会与持久化的 afTodayGiftEnergy 错位导致同一批 bid 重复计数。'''
add('V4767-02-remove-discovery-fullenergy', MF, o2, n2)

# ---- R3: afMergeCollectLine 克数改为读实际到账值(到账点统一累加 gk) ----
o3 = '''    NSInteger cnt = [[d objectForKey:ck] integerValue] + 1;
    NSInteger gm = [[d objectForKey:gk] integerValue] + [grams integerValue];
    [d setInteger:cnt forKey:ck];
    [d setInteger:gm forKey:gk];'''
n3 = '''    (void)grams; // v4.7.67: 发现时满额 remainEnergy 弃用，克数改由到账点按实际能量累加
    NSInteger cnt = [[d objectForKey:ck] integerValue] + 1;
    NSInteger gm = [[d objectForKey:gk] integerValue];
    [d setInteger:cnt forKey:ck];'''
add('V4767-03-merge-line-actual-grams', MF, o3, n3)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
