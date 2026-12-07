# -*- coding: utf-8 -*-
"""v4.7.50 payload 生成器 — 撤销A方案2/4 + 海洋收敛即停
用户要求：
  1) 撤销 v4.7.47 的 A 方案 2+4（进首页随机预热 + 切号后静默期），恢复原聚合调度。
     做法：读取 af_payload_v47470.b64 里 V4747-01/V4747-02 两条规则，把 old/new 对调追加。
  2) 海洋清理封控：小号仅2好友，"清完20人"猜测不成立。真正根因：
     markOceanProbeStoppedToday()（当天停止探测）函数定义了却从未被调用；
     scanOceanForFriends 收敛检测只记信号不停止。好友少时清理数到不了19阈值、好友清完
     又不触发连续失败熔断，于是每轮 queryOceanFriendList+cleanMyOcean 反复发包 → 风控。
     修复：收敛信号触发时调用 markOceanProbeStoppedToday() + 置 oceanLimitReachedToday +
     oceanStopWithReason，当天真正停发，跨天自动恢复。
保留：v4.7.48 海洋分母动态、探测日志静默；v4.7.49 捐蛋检测诊断。
基于 af_payload_v47490.b64（274 条全量）追加。
"""
import base64, gzip, json, sys

def load(p):
    return json.loads(gzip.decompress(base64.b64decode(open(p, encoding='utf-8').read().strip())).decode())

BASE = 'af_payload_v47490.b64'
OUT = 'af_payload_v47500.b64'
rules = load(BASE)
r7470 = load('af_payload_v47470.b64')

NEW = []
# ---------- 1&2. 撤销 A 方案 2/4：把 v4.7.47 两条规则 old/new 对调 ----------
for f, name, old, new in r7470:
    if name in ('V4747-01-record-switch-time', 'V4747-02-home-warmup-switch-cooldown'):
        NEW.append((f, 'V4750-REVERT-' + name, new, old))  # 反转：撤销改动

# ---------- 3. 收敛信号触发时真正停止当天海洋探测 ----------
NEW.append(('antforest/AntForestManager.m', 'V4750-03-ocean-converge-stop',
'''    if (markOceanRoundCandidates((NSInteger)friendIds.count, cleanedTodayCount)) {
        recordTaskDecision(@"海洋清理", @"收敛信号", @"候选与已清理数连续无变化，交由熔断收尾");
    }''',
'''    if (markOceanRoundCandidates((NSInteger)friendIds.count, cleanedTodayCount)) {
        // v4.7.50: 收敛即停——好友少(如小号仅2位)时清理数到不了19阈值、好友清完又不触发连续失败熔断，
        //   旧逻辑只记信号不停发，导致每轮扫描都 queryOceanFriendList+cleanMyOcean 反复发包触发风控。
        //   候选与已清理数连续无变化说明今天确实没得清了，直接标记当天停止探测(跨天自动恢复)，
        //   并置清理熔断，彻底停掉海洋清理链路，避免继续无效请求。
        recordTaskDecision(@"海洋清理", @"收敛信号", @"候选与已清理数连续无变化，今日停止海洋探测清理(跨天恢复)");
        markOceanProbeStoppedToday();
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"oceanLimitReachedToday"];
        [self oceanStopWithReason:@"候选与已清理数连续无变化，今日海洋清理已收敛停止"];
        return;
    }'''))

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
print('历史 274 条重放到内存完成')

fail = []
for f, name, old, new in NEW:
    t = read(f)
    if new in t:
        print(name + ': new 已存在'); continue
    n = t.count(old)
    if n != 1:
        fail.append(name + ': anchor count=' + str(n)); continue
    mem[f] = t.replace(old, new, 1)
    print(name + ': 应用成功')
if fail:
    for m in fail: print('::ERROR::' + m)
    sys.exit(1)

all_rules = rules + NEW
payload = base64.b64encode(gzip.compress(json.dumps(all_rules, ensure_ascii=False).encode('utf-8'))).decode('utf-8')
open(OUT, 'w', encoding='utf-8').write(payload)
print('规则总数:', len(all_rules), '(历史', len(rules), '+ 新增', len(NEW), ')')
print('已写出', OUT, '字节数', len(payload))
