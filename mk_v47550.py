# -*- coding: utf-8 -*-
"""v4.7.55 payload 生成器 — 精简捐蛋/捐步日志：删调试诊断，只留成功完成提示

用户："捐蛋已经成功 捐蛋捐步日志精简一下 给一个任务成功完成的提示就行"。
日志里现在成功时仍刷 4 条 🔍 捐蛋诊断（入口/桥接/检测/动作结果），噪音大。
成功提示本身是 recordStage 的 "✅ 公益捐赠成功·X（detail）" → Manager 归类为
  ⟳[扩展领奖] ... 捐蛋·公益×1，这就是用户要的"任务成功完成提示"，保留。
捐步(walkdonate)无独立诊断块，只有成功提示，保持不动。
删除 4 处诊断块（均为 eggsdonate 专属、每轮/每分钟一条的调试日志）：
  1) runModule 入口诊断块
  2) AFExtFindEvalTarget 桥接诊断块
  3) 检测回包 callback 的诊断块
  4) readActionResult 动作结果诊断块
基于 af_payload_v47540.b64（292 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47540.b64'
OUT = 'af_payload_v47550.b64'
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

# ---------- 规则1：删除入口诊断块 ----------
old1 = '''- (void)runModule:(NSString *)mid {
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
                (long)egDay, (long)30, egCd ? @"已过" : @"未过",
                egHasBridge ? @"有" : @"无"]];
        }
    }
    if (![self enabledForModule:mid]) return;'''
new1 = '''- (void)runModule:(NSString *)mid {
    if (![self enabledForModule:mid]) return;'''
add('V4755-01-remove-entry-diag', 'antforest/AntForestExtModules.m', old1, new1)

# ---------- 规则2：删除桥接诊断块 ----------
old2 = '''    if (!target || ![target respondsToSelector:evalSel]) {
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
new2 = '''    if (!target || ![target respondsToSelector:evalSel]) {
        // v4.7.5：未进入对应容器属常态，静默跳过，不再刷日志
        return;
    }'''
add('V4755-02-remove-bridge-diag', 'antforest/AntForestExtModules.m', old2, new2)

# ---------- 规则3：删除检测回包诊断块 ----------
old3 = '''                // v4.7.49 捐蛋检测诊断：无条件输出一条（无论回包成功/失败/未触发），每轮至多一条不刷屏。
                //   旧版诊断只在 readActionResult(动作链跑完后)输出，若检测回包 ok=NO 则动作链根本不注入、
                //   诊断也不输出，用户只见"全绿"却不知捐蛋卡在检测阶段。这里前移到判定处，直接暴露回包状态。
                if ([mid isEqualToString:@"eggsdonate"]) {
                    NSString *egRaw = raw.length > 60 ? [raw substringToIndex:60] : raw;
                    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                        @"🔍 捐蛋诊断·检测 · 回包%@ · ok=%@ · 摘要=%@",
                        ctxUnavailable ? @"未触发" : (ok ? @"有效" : @"业务失败"),
                        ok ? @"是" : @"否",
                        egRaw.length ? egRaw : @"(空)"]];
                }
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示'''
new3 = '''                // v4.7.55：诊断日志已精简移除；成功由动作结果给出完成提示，异常见下方分支。
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示'''
add('V4755-03-remove-detect-diag', 'antforest/AntForestExtModules.m', old3, new3)

# ---------- 规则4：删除动作结果诊断块 ----------
old4 = '''            // v4.7.46 捐蛋诊断：每次读取动作链结果都输出一条明确诊断（每模块每轮至多一条，不刷屏），
            //   让日志能直接看出捐蛋究竟卡在哪一步：开关未开 / 检测回包无效 / 动作链未跑 / 已成功去重。
            //   开关状态、发包数、领奖数、末包 op、memo 全带，用户反馈日志时可直接定位，无需再来回排查。
            if ([mid isEqualToString:@"eggsdonate"]) {
                BOOL egOn = [[AntForestExtModules sharedInstance] enabledForModule:mid];
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"🔍 捐蛋诊断 · 开关=%@ · 发包%ld/领奖%ld · %@",
                    egOn ? @"开" : @"关", (long)act, (long)claim,
                    detail.length ? detail : @"(无回包数据)"]];
            }
            // 其余（普通模块仅发包未领奖、公益"今日已捐/无可捐"正常去重）静默'''
new4 = '''            // v4.7.55：诊断日志已精简移除；成功由上方"✅ 公益捐赠成功"给出完成提示。
            // 其余（普通模块仅发包未领奖、公益"今日已捐/无可捐"正常去重）静默'''
add('V4755-04-remove-action-diag', 'antforest/AntForestExtModules.m', old4, new4)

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
