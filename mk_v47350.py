#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.35: 修复"收取排行榜（好友榜/PK榜好友）跨天仍显示昨天数据"
#   根因1: 榜单面板 AntForestFriendRankPanel 的 loadRank 直接读
#          afFriendCollectRankToday/afPkFriendCollectRankToday 持久键，
#          跨天清零只在收能量/定时扫描等路径触发；凌晨没收取时直接点开榜，
#          读到的是昨天残留的榜单数据（如"今日合计 1788g"）。
#   根因2: 面板 rankRows 是缓存属性，App 从后台回前台（面板仍开着）时不会重新 loadRank。
#   修复: ① loadRank 开头补一次 checkAndResetTodayEnergyIfNeeded（幂等：同一天不误清）
#         ② viewDidLoad 注册 DidBecomeActive 通知，回前台自动重载榜单
#   注: 这两个榜是插件自己注入的面板，非支付宝官方 UI（上一版判断有误）。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47340.b64')
OUT  = os.path.join(HERE, 'af_payload_v47350.b64')
PE   = 'PortEntry.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=PE):
    rules.append([f, name, old, new])

# ① loadRank 打开前先做跨天校验清零（幂等）
add('V4735-01-loadrank-crossday-reset',
'''- (void)loadRank {
    NSString *key = (self.segment.selectedSegmentIndex == 0) ? @"afFriendCollectRankToday" : @"afPkFriendCollectRankToday";''',
'''- (void)loadRank {
    // v4.7.35: 打开榜单前先做跨天校验——凌晨跨天后若尚未收取，持久键里仍是昨天的榜单残留。
    //  checkAndResetTodayEnergyIfNeeded 幂等（按 todayCollectedEnergyDate 判跨天），同一天不误清。
    [[AntForestManager sharedInstance] checkAndResetTodayEnergyIfNeeded];
    NSString *key = (self.segment.selectedSegmentIndex == 0) ? @"afFriendCollectRankToday" : @"afPkFriendCollectRankToday";''')

# ② 回前台自动重载（面板仍开着时 rankRows 是缓存，不会自己刷新）
add('V4735-02-reload-on-active',
'''- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.98 blue:0.96 alpha:1.0];
    self.title = @"收取排行榜";''',
'''- (void)viewDidLoad {
    [super viewDidLoad];
    // v4.7.35: App 从后台回前台时，面板可能仍开着且 rankRows 缓存了跨天前的数据，自动重载一次。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(loadRank) name:UIApplicationDidBecomeActiveNotification object:nil];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.98 blue:0.96 alpha:1.0];
    self.title = @"收取排行榜";''')

# ---------- 端到端重放 ----------
allrules = prev + rules
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in allrules:
    txt = get(f)
    if new in txt:
        skipped += 1
        continue
    c = txt.count(old)
    if c != 1:
        print(f'ANCHOR FAIL {name} count={c}', file=sys.stderr)
        sys.exit(1)
    files[f] = txt.replace(old, new, 1)
    applied += 1
print(f'端到端重放 OK: applied={applied} skipped={skipped} total={len(allrules)}')

pe = files[PE]
assert '[[AntForestManager sharedInstance] checkAndResetTodayEnergyIfNeeded];' in pe, 'V4735-01 未落地'
assert 'addObserver:self selector:@selector(loadRank) name:UIApplicationDidBecomeActiveNotification' in pe, 'V4735-02 未落地'
# 方括号平衡（新增两行）
for ln in pe.splitlines():
    if 'v4.7.35:' in ln or 'checkAndResetTodayEnergyIfNeeded];' in ln or 'addObserver:self selector:@selector(loadRank)' in ln:
        if ln.count('[') != ln.count(']'):
            print(f'BRACKET FAIL: {ln}', file=sys.stderr); sys.exit(1)
print('V4735-01/V4735-02 落地确认 OK，方括号平衡 OK')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
