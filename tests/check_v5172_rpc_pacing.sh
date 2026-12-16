#!/bin/sh
# v5.1.72 回归：集中发包自动降速 + 软风控降温（不熔断整天任务）
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

# 1) 软风控降温基础设施
chk "$M" 'static BOOL afSoftRiskCooling72(void)' '新增软风控降温判断'
chk "$M" 'static BOOL afNoteSoftRisk72(NSString *memo)' '新增软风控信号识别'
chk "$M" 'afSoftRiskCooldownUntil72' '降温时间戳键存在'
chk "$M" '@"操作存在异常", @"请稍后再试", @"频繁", @"系统繁忙", @"系统出错", @"开小差"' '限流关键词覆盖'
chk "$M" 'if (afNoteSoftRisk72(memo)) [self recordStage:@"⏸ 风控降温' '通用回包命中限流写入降温并记日志'
chk "$M" '不熔断当天任务' '降温不熔断整天'

# 2) 任务队列/海洋清理降温期挂起（保留队列，20 秒重试）
chk "$M" 'if (afSoftRiskCooling72()) {' '任务队列/海洋检查降温'
chk "$M" 'hasQueued72 = (vitalityTaskQueue.count > 0);' '任务队列保留不丢'
chk "$M" 'if (oceanRunning && oceanQueue.count > 0) [self oceanSendNext];' '海洋清理保留队列重试'

# 3) 任务队列包间隔 —— v5.1.77 已撤销拖速，恢复 v5.1.62 快节奏
nochk "$M" 'double delaySec = 2.2 + (arc4random_uniform(1400)' '拖速队列间隔2.2已撤销'
chk   "$M" 'double delaySec = 1.0 + (arc4random_uniform(800)' '队列间隔恢复1.0~1.8s(快)'

# 4) 扩展模块：限流即停保留；v5.1.81 B方案把波次间隔从0.7重新拉回1.5s降密度(用户明确要A+B)
chk "$E" 'afSoftRiskCooldownUntil72' '扩展模块降温期跳过(保留)'
chk   "$E" 'const NSTimeInterval gap5116 = 4.0;' '波次间隔4.0s(v5.1.94并入串行链后进一步降密度)'
nochk "$E" 'const NSTimeInterval gap5116 = 0.7;' '0.7s快节奏已被B方案取代'
nochk "$E" 'var Q=[],IDX=0,GAP=1400' '拖速动作链GAP1400已撤销'
chk   "$E" 'var Q=[],IDX=0,GAP=350,' '动作链GAP保持350ms(快,未动)'
chk "$E" '操作存在异常|请稍后再试|频繁|系统繁忙|系统出错' '动作链回包命中限流立即停发(保留)'
chk "$E" '服务端限流降温，已停止后续连发' '动作链限流停止提示(保留)'
nochk "$E" '(int64_t)(24.0 * NSEC_PER_SEC)' '拖速读取延时24s已撤销'
chk   "$E" '(int64_t)(12.0 * NSEC_PER_SEC)' '读取延时恢复12s(快)'
nochk "$E" 'summaryDelay74' '拖速汇总顺延已撤销'
chk   "$E" '(int64_t)(135.0 * NSEC_PER_SEC)' '汇总延时恢复135s(快)'

echo "ALL PASS v5172 (v5.1.77 恢复速度版)"
