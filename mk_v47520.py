# -*- coding: utf-8 -*-
"""v4.7.52 payload 生成器 — 捐蛋诊断前移到最外层门控 + 桥接失败诊断

背景：用户 14:44 日志（导出时间）里没有任何 "🔍 捐蛋诊断"，但开关"默认开"文案、
  "40/40 全部正常"心跳都在，说明运行版本 >= v4.7.44（默认开引入）却 < v4.7.46
  （第一条捐蛋诊断引入）——即用户装的插件版本滞后，后续加的诊断都没编进去。
另一个层面：即便装上最新版，现有诊断也在链路最深处（检测回包 callback / 动作链读取），
  前面有 5 道静默门控（开关/熔断/每日上限/冷却/无bridge/无WebView target），
  任一拦截都静默 return，诊断根本到不了，用户仍看不到"到底卡在哪"。
修复：在 runModule 入口放一条"无条件、门控前"的入口诊断，把 6 道门控状态一次性拼出来；
  在 AFExtFindEvalTarget 返回 nil 处补一条桥接诊断。按 mid+整分钟去重，不刷屏。
  这样只要扩展模块被调度，就一定能看到 eggsdonate 是被哪道门控拦住。
基于 af_payload_v47510.b64（278 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47510.b64'
OUT = 'af_payload_v47520.b64'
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
print('历史', len(rules), '条重放到内存完成')

# ---------- 规则1：runModule 入口无条件诊断（门控之前） ----------
old1 = '''- (void)runModule:(NSString *)mid {
    if (![self enabledForModule:mid]) return;'''
new1 = '''- (void)runModule:(NSString *)mid {
    // v4.7.52 捐蛋入口诊断：放在所有门控之前，无条件暴露 eggsdonate 被哪道门控拦截。
    //   门控前诊断能回答"为什么完全没有检测回包日志"：开关/熔断/每日上限/冷却/bridge。
    //   按 mid+整分钟去重，同一分钟最多一条，不刷屏。
    if ([mid isEqualToString:@"eggsdonate"]) {
        static NSMutableDictionary *egEntryDiagMin = nil;
        static dispatch_once_t egEntryOnce;
        dispatch_once(&egEntryOnce, ^{ egEntryDiagMin = [NSMutableDictionary dictionary]; });
        NSInteger egMinute = (NSInteger)([[NSDate date] timeIntervalSince1970] / 60);
        NSString *egMinKey = [NSString stringWithFormat:@"%ld", (long)egMinute];
        if (![egMinKey isEqualToString:egEntryDiagMin[@"min"]]) {
            egEntryDiagMin[@"min"] = egMinKey;
            BOOL egOn = [self enabledForModule:mid];
            BOOL egBroken = [self isCircuitBrokenForModule:mid];
            NSInteger egDay = [self.dayCount[mid] integerValue];
            BOOL egCd = [self cooldownPassedForModule:mid];
            id egBridge = self.bridges[mid];
            BOOL egHasBridge = egBridge != nil || [AntForestManager sharedInstance].jsBridge != nil;
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                @"🔍 捐蛋诊断·入口 · 开关%@ · 熔断%@ · 今日%ld包(上限%ld) · 冷却%@ · 网关%@",
                egOn ? @"开" : @"关", egBroken ? @"是" : @"否",
                (long)egDay, (long)kAFExtMaxPerDay, egCd ? @"已过" : @"未过",
                egHasBridge ? @"有" : @"无"]];
        }
    }
    if (![self enabledForModule:mid]) return;'''
add('V4752-01-eggs-entry-diagnostic', 'antforest/AntForestExtModules.m', old1, new1)

# ---------- 规则2：AFExtFindEvalTarget 找不到 WebView 时诊断 ----------
old2 = '''    id target = AFExtFindEvalTarget(bridge);
    if (!target || ![target respondsToSelector:evalSel]) {
        // v4.7.5：未进入对应容器属常态，静默跳过，不再刷日志
        return;
    }'''
new2 = '''    id target = AFExtFindEvalTarget(bridge);
    if (!target || ![target respondsToSelector:evalSel]) {
        // v4.7.52 捐蛋桥接诊断：找不到可执行 JS 的 WebView → 检测包根本没注入，
        //   这正是"有入口诊断却无检测诊断"的根因。每分钟至多一条不刷屏。
        if ([mid isEqualToString:@"eggsdonate"]) {
            static NSInteger egBridgeDiagMin = -1;
            NSInteger egM = (NSInteger)([[NSDate date] timeIntervalSince1970] / 60);
            if (egM != egBridgeDiagMin) {
                egBridgeDiagMin = egM;
                [[AntForestManager sharedInstance] recordStage:
                    @"🔍 捐蛋诊断·桥接 · 无可用WebView目标，检测包未注入（不在庄园页/桥接未绑定）"];
            }
        }
        // v4.7.5：未进入对应容器属常态，静默跳过，不再刷日志
        return;
    }'''
add('V4752-02-eggs-bridge-diagnostic', 'antforest/AntForestExtModules.m', old2, new2)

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
