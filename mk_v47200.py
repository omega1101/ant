#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
"""构造 v4.7.20 payload: 修复答题脚本点入口后空转(root: 开始答题按钮判断被塞在 if(qText) 内)."""
import base64, gzip, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))

# ---------- 读取上一版 payload ----------
prev = json.loads(gzip.decompress(base64.b64decode(open(os.path.join(HERE,'af_payload_v47190.b64'),encoding='utf-8').read().strip())))
assert len(prev) == 156, len(prev)

# V4719-01 NEW = 当前 completionHandler; V4719-02 NEW = 当前 checkAndAnswerOceanQuiz
OLD_HANDLER = prev[154][3]
OLD_METHOD  = prev[155][3]

# ---------- 新 completionHandler: 诊断"探"状态 45s 节流可见 ----------
NEW_HANDLER = r'''((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, js, ^(id res, NSError *err) {
                    if (err || ![res isKindOfClass:NSString.class]) return;
                    NSString *st = (NSString *)res;
                    if (![st hasPrefix:@"[AFQUIZ]"]) return;
                    if ([st isEqualToString:@"[AFQUIZ]skip"]) return;
                    static NSString *sLastQuizStage = nil;
                    static NSTimeInterval sLastQuizStageTime = 0;
                    NSTimeInterval nq = [[NSDate date] timeIntervalSince1970];
                    BOOL diag = [st hasPrefix:@"[AFQUIZ]探"];
                    if ([st isEqualToString:sLastQuizStage] && nq - sLastQuizStageTime < (diag ? 45.0 : 8.0)) return;
                    sLastQuizStage = st; sLastQuizStageTime = nq;
                    [self recordStage:st];
                });'''

# ---------- 新 checkAndAnswerOceanQuiz ----------
NEW_METHOD = r'''- (void)checkAndAnswerOceanQuiz {
    if (!self.enableAutoOceanTasks) return;
    static NSTimeInterval lastQuizCheck = 0;
    NSTimeInterval nowQ = [[NSDate date] timeIntervalSince1970];
    if (nowQ - lastQuizCheck < 4.0) return;
    lastQuizCheck = nowQ;
    // v4.7.20: 修复"点了入口却不答题"。根因:v4.7.19把"开始答题"按钮判断塞进 if(qText) 题目块内部,
    // 答答星球首页只有"开始答题"按钮、还没有题目文字时 qText 为空 → 整块跳过 → 落回入口/idle,脚本空转。
    // 修复:①"开始答题/立即挑战/每日科普问答"提升为全局优先动作(在题目块之前) ②题目/选项识别放宽
    // ③入口点击优先卡片内行动按钮 ④诊断"探"状态节流写日志,下一轮可直接看到卡在哪个页面。
    NSString *quizJS = @(
     "(()=>{try{"
     "const _ak='__afQuizLast3';const _now=Date.now();const _last=+(localStorage.getItem(_ak)||0);if(_now-_last<2000)return '[AFQUIZ]skip';localStorage.setItem(_ak,String(_now));"
     "function tc(el){if(!el)return;try{const r=el.getBoundingClientRect();const x=r.left+r.width/2,y=r.top+r.height/2;const o={bubbles:true,cancelable:true,view:window,clientX:x,clientY:y};try{el.dispatchEvent(new PointerEvent('pointerdown',o));}catch(e){}try{el.dispatchEvent(new MouseEvent('mousedown',o));}catch(e){}try{const t=new Touch({identifier:Date.now(),target:el,clientX:x,clientY:y});el.dispatchEvent(new TouchEvent('touchstart',{bubbles:true,cancelable:true,touches:[t],targetTouches:[t],changedTouches:[t]}));}catch(e){}try{el.dispatchEvent(new PointerEvent('pointerup',o));}catch(e){}try{el.dispatchEvent(new MouseEvent('mouseup',o));}catch(e){}try{const te=new Touch({identifier:Date.now(),target:el,clientX:x,clientY:y});el.dispatchEvent(new TouchEvent('touchend',{bubbles:true,cancelable:true,touches:[],targetTouches:[],changedTouches:[te]}));}catch(e){}try{el.dispatchEvent(new MouseEvent('click',o));}catch(e){}try{el.click();}catch(e){}}catch(e){try{el.click();}catch(e2){}}}"
     "function short(s){return (s||'').replace(/\\s+/g,' ').trim().slice(0,22);}"
     "function clickable(el){return el&&el.getBoundingClientRect().height>0?(el.closest('button,[role=\"button\"],[class*=\"btn\"],[class*=\"button\"],a')||el):null;}"
     "const bodyTxt=(document.body?document.body.innerText||document.body.textContent:'');"
     "const url=String(location.href||'');"
     "function fp(){return url.replace(/^https?:\\/\\//,'').slice(0,44);}"
     "const vw=Array.from(document.querySelectorAll('button,a,[role=\"button\"],[class*=\"btn\"],div,span')).filter(el=>el.getBoundingClientRect().height>0);"
     "const claimBtns=vw.filter(el=>['领取拼图礼包','领拼图礼包','领取礼包','开心收下','领取奖励','下一题','继续答题','继续挑战','知道了','收下','完成答题','领取拼图'].indexOf((el.innerText||el.textContent||'').trim())>=0);"
     "if(claimBtns.length){tc(clickable(claimBtns[0])||claimBtns[0]);return '[AFQUIZ]点击收尾['+short(claimBtns[0].innerText)+']';}"
     "const startBtns=vw.filter(el=>{const t=(el.innerText||el.textContent||'').trim();return (t.indexOf('开始答题')>=0||t.indexOf('立即答题')>=0||t.indexOf('去答题')>=0||t.indexOf('开始挑战')>=0||t.indexOf('立即挑战')>=0||t.indexOf('每日科普问答')>=0||(t.indexOf('开始')>=0&&t.indexOf('答')>=0))&&t.length<=26;});"
     "if(startBtns.length){tc(clickable(startBtns[0])||startBtns[0]);return '[AFQUIZ]点击开始['+short(startBtns[0].innerText)+']';}"
     "const qRe=/[？?]|哪项|以下|不包括|属于|不是|下列说法|正确的是|错误的是|哪一项|哪个/;"
     "const qCands=vw.filter(el=>{const t=(el.innerText||el.textContent||'').trim();return t.length>=6&&t.length<=160&&qRe.test(t)&&el.children.length<=4;});"
     "qCands.sort((a,b)=>((a.innerText||a.textContent||'').length)-((b.innerText||b.textContent||'').length));"
     "const qEl=qCands[0]||null,qText=qEl?(qEl.innerText||qEl.textContent||'').trim():'';"
     "if(qText){"
     " const box=(qEl.closest('[class*=\"card\"],[class*=\"content\"],[class*=\"question\"],[class*=\"modal\"],[class*=\"dialog\"],[class*=\"quiz\"]')||qEl.parentElement.parentElement||qEl.parentElement||document.body);"
     " let opts=Array.from(box.querySelectorAll('button,[role=\"button\"],[class*=\"option\"],[class*=\"answer\"],[class*=\"btn\"],div,span,li')).filter(el=>{const r=el.getBoundingClientRect();if(r.height<=0||r.height>200||r.width<20)return false;const t=(el.innerText||el.textContent||'').trim();if(!t||t===qText||qText.indexOf(t)>=0||t.indexOf('题目来源')>=0||t.indexOf('答答星球')>=0||t.indexOf('科普问答')>=0||t.length<1||t.length>40)return false;return true;});"
     " const seen={},uniq=[];for(const o of opts){const t=(o.innerText||o.textContent||'').trim();if(!seen[t]){seen[t]=1;uniq.push({el:o,t:t});}}opts=uniq;"
     " if(opts.length>=2){tc(clickable(opts[0].el)||opts[0].el);return '[AFQUIZ]答题['+short(qText)+']→选['+short(opts[0].t)+']共'+opts.length+'项';}"
     " return '[AFQUIZ]探[题:'+short(qText)+'|选项'+opts.length+']';"
     "}"
     "const submitBtns=vw.filter(el=>{const t=(el.innerText||el.textContent||'').trim();return (t==='提交'||t==='确定'||t==='确认答案'||t==='提交答案')&&el.getBoundingClientRect().height>0;});"
     "if(submitBtns.length){tc(clickable(submitBtns[0])||submitBtns[0]);return '[AFQUIZ]点击提交['+short(submitBtns[0].innerText)+']';}"
     "const entries=vw.filter(el=>{const t=(el.innerText||el.textContent||'').trim();return (t.indexOf('答题学海洋知识')>=0||t.indexOf('答题学知识')>=0||t.indexOf('每日科普')>=0||t.indexOf('科普问答')>=0||t.indexOf('学海洋知识')>=0)&&t.length<=50;});"
     "if(entries.length){let target=entries[0];const card=target.closest('[class*=\"task\"],[class*=\"item\"],[class*=\"card\"],li')||target.parentElement;if(card){const act=Array.from(card.querySelectorAll('button,a,[class*=\"btn\"],[role=\"button\"]')).find(b=>/去|答|完成|立即|参与|挑战|领取/.test((b.innerText||'').trim()));if(act)target=act;}tc(clickable(target)||target);return '[AFQUIZ]点入口['+short(target.innerText)+']';}"
     "if(bodyTxt.indexOf('答答星球')>=0||bodyTxt.indexOf('科普问答')>=0||(bodyTxt.indexOf('题')>=0&&url.length>0)){return '[AFQUIZ]探[答题域|'+fp()+']';}"
     "return '[AFQUIZ]idle';"
     "}catch(e){return '[AFQUIZ]异常:'+String(e.message||e).slice(0,40);}})()"
    );
    [self executeQuizScriptOnVisibleWebView:quizJS];
}'''

# ---------- 新规则 ----------
new_rules = [
    ['antforest/AntForestManager.m', 'V4720-01-quiz-handler-diag', OLD_HANDLER, NEW_HANDLER],
    ['antforest/AntForestManager.m', 'V4720-02-quiz-startbtn-global', OLD_METHOD, NEW_METHOD],
]
payload = prev + new_rules

# ---------- 端到端重放:从基线应用全部 158 条 ----------
def check_anchor(txt, old, label):
    c = txt.count(old)
    if c != 1:
        print(f'ANCHOR FAIL {label}: count={c}', file=sys.stderr); sys.exit(1)
    return txt.replace(old, new, 1) if False else txt

files = {}
def get(f):
    if f not in files: files[f] = open(os.path.join(HERE,f),encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in payload:
    txt = get(f)
    if new in txt:
        skipped += 1; continue
    c = txt.count(old)
    if c != 1:
        print(f'REPLAY FAIL {name}: anchor count={c}', file=sys.stderr); sys.exit(1)
    files[f] = txt.replace(old, new, 1); applied += 1
print(f'REPLAY OK: applied={applied} skipped={skipped} total={len(payload)}')
m = files['antforest/AntForestManager.m']
assert OLD_HANDLER not in m and NEW_HANDLER in m, 'handler not patched'
assert OLD_METHOD not in m and NEW_METHOD in m, 'method not patched'
print('VERIFY OK: new handler + new method both present in replayed source')

# ---------- JS 语法验证:提取 OC 拼接字符串里的 JS ----------
def extract_js(method):
    # 收集 @"(" 与 ")" 之间所有 "..." C 字符串
    segs = re.findall(r'"((?:[^"\\]|\\.)*)"', method)
    # 只取从 "(()=>{" 开始到以 "})()" 结束的段
    out = []
    started = False
    for s in segs:
        if not started and '(()=>{' in s: started = True
        if started:
            out.append(s)
            if '})()' in s: break
    if not started: return None
    # C 字符串反转义: \" -> "  \\ -> \  (本脚本里 JS 只用了这两种)
    js = ''
    for s in out:
        i = 0
        while i < len(s):
            if s[i] == '\\' and i+1 < len(s):
                nxt = s[i+1]
                js += {'"':'"','\\':'\\','n':'\n'}.get(nxt, nxt)
                i += 2
            else:
                js += s[i]; i += 1
    return js

js = extract_js(NEW_METHOD)
if js is None:
    print('JS EXTRACT FAIL', file=sys.stderr); sys.exit(1)
open('/tmp/v47200_quiz.js','w',encoding='utf-8').write(js)
print('JS extracted, length =', len(js))

# ---------- 写出 payload ----------
out_b64 = os.path.join(HERE,'af_payload_v47200.b64')
raw = json.dumps(payload, ensure_ascii=False, separators=(',',':')).encode('utf-8')
open(out_b64,'w',encoding='utf-8').write(base64.b64encode(gzip.compress(raw)).decode())
print('wrote', out_b64, 'rules =', len(payload), 'bytes =', os.path.getsize(out_b64))
