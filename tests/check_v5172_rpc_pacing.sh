#!/bin/sh
# v5.1.72 回归：集中发包自动降速 + 软风控降温（不熔断整天任务）
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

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

# 3) 任务队列包间隔拉长
chk "$M" 'double delaySec = 2.2 + (arc4random_uniform(1400)' '任务队列包间隔已拉长(v5174再调)'
chk "$M" 'delaySec = 3.6 + (arc4random_uniform(1000)' 'finish包间隔已拉长(v5174再调)'

# 4) 扩展模块：波次错峰、动作链间隔、限流即停、读取/汇总延时
chk "$E" 'afSoftRiskCooldownUntil72' '扩展模块降温期跳过'
chk "$E" 'const NSTimeInterval gap5116 = 1.5;' '扩展波次批内间隔(v5174再调)'
chk "$E" 'double jitter5116 = arc4random_uniform(601) / 1000.0;' '扩展波次抖动0~0.6s'
chk "$E" 'var Q=[],IDX=0,GAP=1400' '动作链基础间隔1400ms(v5174再调)'
chk "$E" 'setTimeout(next,GAP+Math.floor(Math.random()*500))' '动作链每包随机0~500ms'
chk "$E" '操作存在异常|请稍后再试|频繁|系统繁忙|系统出错' '动作链回包命中限流立即停发'
chk "$E" '服务端限流降温，已停止后续连发' '动作链限流停止提示'
chk "$E" '(int64_t)(24.0 * NSEC_PER_SEC)' '动作结果读取延时24s'
chk "$E" 'summaryDelay74 = 90.0' '轮末汇总按批次顺延(v5174)'

echo "ALL PASS v5172"
