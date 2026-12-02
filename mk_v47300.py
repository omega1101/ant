#!/usr/bin/env python3.11
# v4.7.30: RPC抓包探针（默认关的独立开关）
# 复用已无条件 hook 的 _doFlushMessageQueue，开关开启时把每次 RPC 发包的
# operationType + requestData + 页面URL 记进可导出主日志（🎯[抓包] 前缀，不归类不静默）。
# 所有锚点基于「应用全部历史 payload 后」的重放源码。
import base64, gzip, json

BASE = 'af_payload_v47290.b64'
OUT  = 'af_payload_v47300.b64'

rules = []
def add(name, old, new):
    rules.append(['PortEntry.m', name, old, new])

# 1) .h 属性声明（默认 NO，不污染日常日志）
rules.append(['antforest/AntForestManager.h', 'V4730-01-property',
    '@property (assign, nonatomic) BOOL enablePkRankCollect; // PK榜能量收取（被动捕获好友）',
    '@property (assign, nonatomic) BOOL enablePkRankCollect; // PK榜能量收取（被动捕获好友）\n'
    '@property (assign, nonatomic) BOOL enableRPCProbe; // v4.7.30 RPC抓包探针（默认关）：把每次发包的operationType+requestData记入可导出日志'])

# 2) 配置加载：默认 NO（boolForKey 缺省即 NO），只有显式开过才是 YES
add('V4730-02-loadconfig',
    '    manager.enablePkRankCollect = [defaults objectForKey:@"enablePkRankCollect"] ? [defaults boolForKey:@"enablePkRankCollect"] : NO;',
    '    manager.enablePkRankCollect = [defaults objectForKey:@"enablePkRankCollect"] ? [defaults boolForKey:@"enablePkRankCollect"] : NO;\n'
    '    manager.enableRPCProbe = [defaults boolForKey:@"enableRPCProbe"]; // v4.7.30 默认关')

# 3) 面板控件：在 extEntry 之后追加探针开关行
add('V4730-03-panel-control',
    '    UIButton *extEntry = [self settingsButtonWithTitle:@"扩展模块（14 项）" detail:@"Dodo/阅读/新村/运动/金豆/消费金/保护地/果园 + 果园签到/领肥料/抽奖/会员森林合种树 + 捐蛋/行走捐公益(默认关) · 逐项开关与有效性状态" icon:@"puzzlepiece.fill" action:@selector(showExtModules)];',
    '    UIButton *extEntry = [self settingsButtonWithTitle:@"扩展模块（14 项）" detail:@"Dodo/阅读/新村/运动/金豆/消费金/保护地/果园 + 果园签到/领肥料/抽奖/会员森林合种树 + 捐蛋/行走捐公益(默认关) · 逐项开关与有效性状态" icon:@"puzzlepiece.fill" action:@selector(showExtModules)];\n'
    '    \n'
    '    UIButton *rpcProbe = [self settingsButtonWithTitle:@"RPC抓包探针（默认关）" detail:@"开启后把支付宝页面每次RPC发包的 operationType 与 requestData 原文写入日志，供抓包分析；抓完请关闭" icon:@"antenna.radiowaves.left.and.right" action:nil];\n'
    '    UISwitch *rpcProbeSwitch = [[UISwitch alloc] init]; rpcProbeSwitch.on = AntForestManager.sharedInstance.enableRPCProbe; rpcProbeSwitch.translatesAutoresizingMaskIntoConstraints = NO; [rpcProbeSwitch addTarget:self action:@selector(toggleRPCProbe:) forControlEvents:UIControlEventValueChanged]; [rpcProbe addSubview:rpcProbeSwitch];')

# 4) addSubview：追加 rpcProbe
add('V4730-04-addsubview',
    '[contentView addSubview:pkRank]; [contentView addSubview:extEntry];',
    '[contentView addSubview:pkRank]; [contentView addSubview:extEntry]; [contentView addSubview:rpcProbe];')

# 5) 约束链：extEntry.bottom 不再绑 contentView，改绑 rpcProbe.top；rpcProbe.bottom 绑 contentView
add('V4730-05-constraints',
    '        [extEntry.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-24],',
    '        [rpcProbe.topAnchor constraintEqualToAnchor:extEntry.bottomAnchor constant:12], [rpcProbe.leadingAnchor constraintEqualToAnchor:selfCollect.leadingAnchor], [rpcProbe.trailingAnchor constraintEqualToAnchor:selfCollect.trailingAnchor], [rpcProbe.heightAnchor constraintEqualToConstant:70],\n'
    '        [rpcProbe.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-24],\n'
    '        [rpcProbeSwitch.trailingAnchor constraintEqualToAnchor:rpcProbe.trailingAnchor constant:-18], [rpcProbeSwitch.centerYAnchor constraintEqualToAnchor:rpcProbe.centerYAnchor],')

# 6) toggle 方法
add('V4730-06-toggle',
    '- (void)togglePkRankCollect:(UISwitch *)sender { AntForestManager.sharedInstance.enablePkRankCollect = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enablePkRankCollect"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"PK榜收取 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }',
    '- (void)togglePkRankCollect:(UISwitch *)sender { AntForestManager.sharedInstance.enablePkRankCollect = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enablePkRankCollect"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"PK榜收取 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }\n'
    '- (void)toggleRPCProbe:(UISwitch *)sender { AntForestManager.sharedInstance.enableRPCProbe = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableRPCProbe"]; [[AntForestManager sharedInstance] clearProbeLogs]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"RPC抓包探针 · 已%@（抓完请关闭）", sender.on ? @"开启，接下来页面每次发包都会记入日志" : @"关闭"]]; }')

# 7) hook 探针段：在 #if ENABLE_PROBE_LOGS 的 #endif 之后、@catch 之前插入运行时开关逻辑。
#    msgStr 已是 JS→native 消息全文（含 operationType/requestData），urlStr 为当前页面 URL。
add('V4730-07-hook',
    '        }\n#endif\n    } @catch (NSException *e) {}\n    \n    if (originalDoFlushMessageQueue) {',
    '        }\n#endif\n'
    '        // v4.7.30 RPC抓包探针：运行时开关（默认关），把完整发包原文记进可导出主日志。\n'
    '        if ([AntForestManager sharedInstance].enableRPCProbe && msgStr.length) {\n'
    '            NSString *probeBody = msgStr.length > 4000 ? [msgStr substringToIndex:4000] : msgStr;\n'
    '            probeBody = [probeBody stringByReplacingOccurrencesOfString:@"\\n" withString:@" "];\n'
    '            NSString *pageHint = urlStr.length > 160 ? [urlStr substringToIndex:160] : urlStr;\n'
    '            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"🎯[抓包] 页面:%@ ｜ 发包:%@", pageHint, probeBody]];\n'
    '        }\n'
    '    } @catch (NSException *e) {}\n'
    '    \n'
    '    if (originalDoFlushMessageQueue) {')

# ---- 端到端重放：历史全部规则 + 本次新规则 ----
hist = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())))
files = {}
def get(f):
    if f not in files:
        files[f] = open(f, encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in hist:
    txt = get(f)
    if new in txt:
        skipped += 1
        continue
    c = txt.count(old)
    if c != 1:
        print('HIST FAIL', name, c)
        raise SystemExit(1)
    files[f] = txt.replace(old, new, 1)
    applied += 1
print(f'历史重放 OK applied={applied} skipped={skipped} total={len(hist)}')

for f, name, old, new in rules:
    txt = get(f)
    if new in txt:
        print('NEW already applied, skip', name)
        continue
    c = txt.count(old)
    if c != 1:
        print('NEW ANCHOR FAIL', name, c)
        raise SystemExit(1)
    files[f] = txt.replace(old, new, 1)
    print('NEW applied', name)

allrules = hist + rules
out = base64.b64encode(gzip.compress(json.dumps(allrules, ensure_ascii=False).encode('utf-8'))).decode('ascii')
open(OUT, 'w', encoding='utf-8').write(out)
print(f'OK -> {OUT}  总规则 {len(allrules)}  本次新增 {len(rules)}')
