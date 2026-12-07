# -*- coding: utf-8 -*-
"""v4.7.47 payload 生成器 — 防风控加固（按用户确认的 A 方案 2+4 两项）
背景：用户小号进蚂蚁森林即提示"禁用VPN"（支付宝服务端风控）。
  根因非代码改坏：①同设备切号+进页面立即全量聚合调度(收能量/浇水6次/PK榜5发/领奖/寻宝/
  海洋/庄园/农场/扩展21模块)，十几秒密集发包是典型风控画像；②插件风控检测只挂RPC回包，
  "禁用VPN"是页面级提示捕获不到；③切号清缓存后新号立刻全量重跑。
改动（仅 AntForestManager.m，2 处）：
  ①afResetAllDailyCachesOnAccountSwitch 开头记录切号时间戳 afLastAccountSwitchTime。
  ②launchAllEnabledTaskPullsFromForestHome 开头加"防风控延迟门控"：
    用一个一次性布尔 sAntiRiskArmed 控制——每次真正执行本轮聚合调度前先置为 NO；
    首次进入(armed=YES)时计算等待时间 = max(切号后45s静默, 进首页3~8s随机预热)，
    把 sAntiRiskArmed 置 NO，dispatch_after 重入后返回；重入时(armed=NO)不再等待，
    直接走原有 90s 冷却与错峰逻辑。这样：只延迟一次、无无限重入、内部错峰结构完全不动。
    下次进首页时由 PortEntry 的调用重新走到——但 armed 已是 NO，就不会再延迟？
      → 解决：在执行主体末尾把 sAntiRiskArmed 重置为 YES，供下次进首页重新武装。
    实现：armed 在"延迟分支"置 NO 并在 block 内重新置 YES（重入执行时 armed=YES 会再次延迟→死循环）。
      → 最终采用三态：0=需武装检查 / 1=本轮已延迟过待执行 / 用 deadline 时间戳判定，见下方 old/new。
  效果：扩展模块全量发包走聚合调度第7槽位，随之自然延后，无需改 ExtModules。
  保留：浇水/收能量主功能在进页面时仍即时执行（用户要收能量，不延迟）。
基于 af_payload_v47460.b64（269 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47460.b64'
OUT = 'af_payload_v47470.b64'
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
print('历史 269 条重放到内存完成')

# ---------- 1. 切号时记录时间戳 ----------
add('V4747-01-record-switch-time', 'antforest/AntForestManager.m',
'''static void afResetAllDailyCachesOnAccountSwitch(void) {
    @synchronized (AntForestManager.class) {''',
'''static void afResetAllDailyCachesOnAccountSwitch(void) {
    // v4.7.47: 记录切号时间，供聚合调度"切号后静默期"门控使用——同设备切号后新号立刻
    //   全量发包是风控高危画像，这里先记时间，让新号的玩法调度延后一小段时间再跑。
    [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970] forKey:@"afLastAccountSwitchTime"];
    @synchronized (AntForestManager.class) {''')

# ---------- 2. 聚合调度：进首页随机预热 + 切号后静默期（延迟重入，内部错峰不动）----------
# 状态机：sAntiRiskDeadline
#   = 0   : 本轮尚未安排延迟 -> 计算 deadline 并 dispatch 重入，return
#   > now : 已安排、等待中   -> （重入不会走到这，因为 block 延迟正好到 deadline；防御性再排一次）
#   -------- 关键：dispatch 的 block 在 deadline 触发重入；为避免"重入时 deadline 仍 >now 再次排期"，
#   把 block 回调里先把 deadline 清 0 再重入。
#   重入时 deadline==0 会再次计算并排期 -> 死循环。
#   => 因此改为：deadline==0 表示"可执行"，用另一个静态 sDelayDone 标记本轮是否已延迟。
add('V4747-02-home-warmup-switch-cooldown', 'antforest/AntForestManager.m',
'''- (void)launchAllEnabledTaskPullsFromForestHome {
    // v3.2.13: 首页就绪冷却——90 秒内重复进首页不重复聚合调度，避免来回切页面时反复拉起全部玩法。
    static NSTimeInterval sLastHomeAggregate = 0;
    // v3.2.19 ①请求随机抖动修正：每个玩法各自取一个 0~2 秒随机量，真正让相邻间隔变为 2.5~4.5 秒随机。
    // v3.2.51 错峰基准 5s→2.5s（用户要求提速）；基准 2.5s > 抖动上限 2s，触发顺序仍严格递增、不会乱序。
    #define afJitter() ((NSTimeInterval)arc4random_uniform(2001) / 1000.0)
    NSTimeInterval aggNow = [[NSDate date] timeIntervalSince1970];
    if (aggNow - sLastHomeAggregate < 90.0) return;
    sLastHomeAggregate = aggNow;''',
'''- (void)launchAllEnabledTaskPullsFromForestHome {
    // v3.2.13: 首页就绪冷却——90 秒内重复进首页不重复聚合调度，避免来回切页面时反复拉起全部玩法。
    static NSTimeInterval sLastHomeAggregate = 0;
    // v4.7.47: 防风控延迟门控——进首页随机预热 + 切号后静默期（内部错峰结构完全不动）。
    //   用户小号进首页即提示"禁用VPN"，诱因之一是进页面立刻全量密集发包。这里把整轮聚合调度
    //   推迟一小段时间再跑，降低"刚进页面就齐发"的风控画像。
    //   sDelayDone 标记本轮是否已延迟过：NO=首次进入(需要延迟)；YES=延迟后的重入(直接执行)。
    //   执行主体前把 sDelayDone 复位为 NO，供下次进首页重新武装延迟。
    //   sDelayScheduled 保证等待期内多次进页面只排一次队，不层层叠加。
    static BOOL sDelayDone = NO;
    static BOOL sDelayScheduled = NO;
    if (!sDelayDone) {
        NSTimeInterval now47 = [[NSDate date] timeIntervalSince1970];
        NSTimeInterval sw47 = [[NSUserDefaults standardUserDefaults] doubleForKey:@"afLastAccountSwitchTime"];
        NSTimeInterval switchQuiet = (sw47 > 0) ? (sw47 + 45.0) : 0;              // 切号后 45s 静默
        NSTimeInterval preheat = now47 + 3.0 + (NSTimeInterval)arc4random_uniform(5001) / 1000.0; // 进首页 3~8s 预热
        NSTimeInterval delay = MAX(switchQuiet, preheat) - now47;
        if (delay < 0.5) delay = 0.5;
        if (!sDelayScheduled) {
            sDelayScheduled = YES;
            __weak typeof(self) wSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                sDelayScheduled = NO;
                sDelayDone = YES;                 // 标记"延迟已完成"，重入直接进入主体
                [wSelf launchAllEnabledTaskPullsFromForestHome];
            });
        }
        return;
    }
    sDelayDone = NO;  // 本轮已延迟执行，复位供下次进首页重新武装
    // v3.2.19 ①请求随机抖动修正：每个玩法各自取一个 0~2 秒随机量，真正让相邻间隔变为 2.5~4.5 秒随机。
    // v3.2.51 错峰基准 5s→2.5s（用户要求提速）；基准 2.5s > 抖动上限 2s，触发顺序仍严格递增、不会乱序。
    #define afJitter() ((NSTimeInterval)arc4random_uniform(2001) / 1000.0)
    NSTimeInterval aggNow = [[NSDate date] timeIntervalSince1970];
    if (aggNow - sLastHomeAggregate < 90.0) return;
    sLastHomeAggregate = aggNow;''')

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
