# -*- coding: utf-8 -*-
"""v4.7.46 payload 生成器 — 自动捐蛋排查修复
背景：v4.7.3（成功版）到 v4.7.45 的捐蛋动作链/门控/端点逐字一致，代码没被改坏。
  真正原因：①老用户 v4.7.0~v4.7.43 默认关时期已把 afext_enable_eggsdonate=0 写入
  NSUserDefaults，v4.7.44 的"默认开启"只对无 key 的新用户生效，老用户仍是关的；
  ②iOS 上 listActivityInfo 端点是否有效需靠回包日志确认。
改动：
  1) enabledForModule: 加一次性迁移——eggsdonate 若存值为 NO 且迁移标记未设，强制设为 YES
     （用独立标记 afext_mig_eggs_4746 防止覆盖用户之后的主动关闭）。
  2) DK key v473 -> v476：让今天可重新尝试一次，绕开 v4.7.3 可能残留的"今日已捐"。
  3) 面板文案"默认关"->"默认开"（两处）。
  4) 诊断日志：readActionResultForModule 针对 eggsdonate 无条件输出一条
     🔍 捐蛋诊断（开关状态/发包数/领奖数/memo），每模块每轮至多一条，不刷屏，
     下次日志能直接看到卡在哪一步。
基于 af_payload_v47450.b64（264 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47450.b64'
OUT = 'af_payload_v47460.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

# 先重放历史规则到内存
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
print('历史 264 条重放到内存完成')

# ---------- 1. 强制开启迁移（eggsdonate 老用户存值为 NO 时纠正一次）----------
add('V4746-01-eggs-force-enable-migration', 'antforest/AntForestExtModules.m',
'''- (BOOL)enabledForModule:(NSString *)moduleId {
    if (!moduleId.length) return NO;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *key = [kAFExtEnablePrefix stringByAppendingString:moduleId];
    if ([d objectForKey:key] == nil) {''',
'''- (BOOL)enabledForModule:(NSString *)moduleId {
    if (!moduleId.length) return NO;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *key = [kAFExtEnablePrefix stringByAppendingString:moduleId];
    // v4.7.46: 一次性迁移——v4.7.0~v4.7.43 捐蛋默认关时期，老用户已把 afext_enable_eggsdonate=0
    //   写入 NSUserDefaults；v4.7.44 的"默认开启"只对"无 key"的新用户生效，老用户实际仍是关的，
    //   这就是"改了默认开启却仍不捐蛋"的根因。这里对存值为 NO 的老用户纠正一次；用独立迁移标记
    //   保证只迁移一次，之后用户若主动关闭则尊重其选择、不再覆盖。
    if ([moduleId isEqualToString:@"eggsdonate"] &&
        [d objectForKey:key] != nil && ![d boolForKey:key] &&
        ![d boolForKey:@"afext_mig_eggs_4746"]) {
        [d setBool:YES forKey:key];
        [d setBool:YES forKey:@"afext_mig_eggs_4746"];
        [d synchronize];
    }
    if ([d objectForKey:key] == nil) {''')

# ---------- 2. DK key v473 -> v476 ----------
add('V4746-02-eggs-dk-bump', 'antforest/AntForestExtModules.m',
'''        return @"var DK='__afeg_v473_eggs_'+new Date().toISOString().slice(0,10);"''',
'''        // v4.7.46: DK key v473->v476，升级后当天可重新尝试一次，绕开旧版可能残留的"今日已捐"标记。
        return @"var DK='__afeg_v476_eggs_'+new Date().toISOString().slice(0,10);"''')

# ---------- 3a. 面板文案 Title ----------
add('V4746-03-title-text', 'antforest/AntForestExtModules.m',
'''        @"eggsdonate":   @"捐蛋·公益（默认关）",''',
'''        @"eggsdonate":   @"捐蛋·公益（默认开）",''')

# ---------- 3b. 面板详情文案 ----------
add('V4746-04-detail-text', 'antforest/AntForestExtModules.m',
'''        @"eggsdonate":   @"捐蛋·公益（默认关）：庄园爱心蛋捐给公益项目，每次1颗、每天1次。真实公益行为，不可逆，请谨慎开启",''',
'''        @"eggsdonate":   @"捐蛋·公益（默认开）：庄园爱心蛋捐给公益项目，每次1颗、每天1次。真实公益行为，不可逆，请谨慎开启",''')

# ---------- 4. 诊断日志：readActionResultForModule 内针对 eggsdonate 无条件输出一条 ----------
add('V4746-05-eggs-diagnostic-log', 'antforest/AntForestExtModules.m',
'''            // 其余（普通模块仅发包未领奖、公益"今日已捐/无可捐"正常去重）静默
            // 清理 window/localStorage，便于下一轮重新统计''',
'''            // v4.7.46 捐蛋诊断：每次读取动作链结果都输出一条明确诊断（每模块每轮至多一条，不刷屏），
            //   让日志能直接看出捐蛋究竟卡在哪一步：开关未开 / 检测回包无效 / 动作链未跑 / 已成功去重。
            //   开关状态、发包数、领奖数、末包 op、memo 全带，用户反馈日志时可直接定位，无需再来回排查。
            if ([mid isEqualToString:@"eggsdonate"]) {
                BOOL egOn = [[AntForestExtModules sharedInstance] enabledForModule:mid];
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"🔍 捐蛋诊断 · 开关=%@ · 发包%ld/领奖%ld · %@",
                    egOn ? @"开" : @"关", (long)act, (long)claim,
                    detail.length ? detail : @"(无回包数据)"]];
            }
            // 其余（普通模块仅发包未领奖、公益"今日已捐/无可捐"正常去重）静默
            // 清理 window/localStorage，便于下一轮重新统计''')

# ---------- 校验并写出 ----------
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
