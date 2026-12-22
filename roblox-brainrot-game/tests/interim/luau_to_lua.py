"""Translates the Luau subset this game uses into Lua 5.4 text, keeping line numbers.

A stopgap for machines without a Luau VM: it checks syntax and drops types, but it is not Luau. The real
check is tests/runner. Unsupported syntax raises SyntaxError rather than being guessed at.
"""
import re

TOK=re.compile(r'(?P<ws>\s+|--\[\[.*?\]\]|--[^\n]*)|(?P<num>0x[0-9a-fA-F]+|\d[\d_]*\.?\d*(?:[eE][+-]?\d+)?|\.\d+)|(?P<name>[A-Za-z_]\w*)|(?P<str>"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\')|(?P<interp>`[^`]*`)|(?P<op>\.\.\.|\.\.=|::|->|//=|//|\+=|-=|\*=|/=|\^=|%=|==|~=|<=|>=|\.\.|[-+*/%^#<>=(){}\[\];:,.?|&@])',re.S)
KW=set('and break do else elseif end false for function if in local nil not or repeat return then true until while'.split())
BIN={'or':1,'and':2,'<':3,'>':3,'<=':3,'>=':3,'~=':3,'==':3,'..':5,'+':6,'-':6,'*':7,'/':7,'//':7,'%':7,'^':10}
def num(v):
    # Luau has only doubles. Float literals keep Lua 5.4 from doing integer arithmetic.
    v=v.replace('_','')
    if v[:2] in('0x','0X'): v=str(int(v,16))
    return v if re.search('[.eE]',v) else v+'.0'
class P:
    def __init__(s,src,name):
        s.name=name;s.t=[];i=0
        while i<len(src):
            m=TOK.match(src,i)
            if not m: raise SyntaxError(f'{name}:{src.count(chr(10),0,i)+1} char {src[i]!r}')
            if m.lastgroup!='ws': s.t.append((m.lastgroup,m.group(),src.count('\n',0,i)+1))
            i=m.end()
        s.t.append(('eof','<eof>',0));s.i=0;s.lc=[];s.line=1;s.va=True
    def v(s,k=0): return s.t[s.i+k][1]
    def k(s,k=0): return s.t[s.i+k][0]
    def err(s,m=''): raise SyntaxError(f'{s.name}:{s.t[s.i][2]} near {s.v()!r} {m}')
    def nx(s): s.i+=1; return s.t[s.i-1][1]
    def ex(s,x):
        if s.v()!=x or s.k()=='str': s.err('expected '+x)
        return s.nx()
    def ac(s,x):
        if s.v()==x and s.k()!='str': s.i+=1; return True
    def nm(s):
        if s.k()!='name' or s.v() in KW: s.err('name')
        return s.nx()
    def ty(s):
        s.ty1()
        while s.v() in('|','&'): s.nx(); s.ty1()
    def ty1(s):
        if s.ac('{'):
            while not s.ac('}'):
                if s.v()=='[' : s.nx();s.ty();s.ex(']');s.ex(':');s.ty()
                elif s.k()=='name' and s.v(1)==':': s.nx();s.nx();s.ty()
                else: s.ty()
                if not s.ac(','): s.ex('}');break
        elif s.ac('('):
            while not s.ac(')'):
                if s.ac('...'): pass
                if s.k()=='name' and s.v(1)==':': s.nx();s.nx()
                if s.v()!=')': s.ty()
                if not s.ac(','): s.ex(')');break
            if s.ac('->'): s.ty()
        elif s.k()=='str' or s.v()=='nil' : s.nx()
        else:
            s.nm()
            while s.ac('.'): s.nm()
        while s.ac('?'): pass
    def prim(s):
        if s.ac('('): e='('+s.e()+')'; s.ex(')')
        else: e=s.nm()
        call=False
        while True:
            v=s.v()
            if s.k()=='str': break
            if v=='.': s.nx(); e+='.'+s.nm();call=False
            elif v=='[': s.nx(); e+='['+s.e()+']'; s.ex(']');call=False
            elif v==':' : s.nx(); e+=':'+s.nm(); e+=s.args();call=True
            elif v=='(' : e+=s.args();call=True
            else: break
        return e,call
    def args(s):
        s.ex('(');a=[]
        if not s.ac(')'):
            a.append(s.e())
            while s.ac(','): a.append(s.e())
            s.ex(')')
        return '('+', '.join(a)+')'
    def simple(s):
        k,v=s.k(),s.v()
        if k=='num': s.nx(); r=num(v)
        elif k=='str': s.nx(); r=v
        elif k=='interp':
            s.nx(); parts=re.split(r'\{(.*?)\}',v[1:-1]); o=[]
            for i,x in enumerate(parts):
                if i%2:
                    q=P(x,s.name+':interp');q.va=s.va;o.append('('+q.e()+')')
                    if q.k()!='eof': q.err()
                elif x: o.append('"'+x.replace('"','\\"')+'"')
            r='__cat('+','.join(o)+')'
        elif v in('nil','true','false','...'): s.nx(); r=v
        elif v=='{': r=s.tab()
        elif v=='function': s.nx(); r='function'+s.fbody()
        elif v=='if':
            s.nx();c=s.e();s.ex('then');a=s.e()
            d='...' if s.va else '';r='__if('+c+',function('+d+') return '+a+' end,function('+d+') return '
            if s.v()=='elseif': s.t[s.i]=('name','if',s.t[s.i][2]); r+=s.simple()
            else: s.ex('else'); r+=s.e()
            r+=' end'+(',...' if s.va else '')+')'
        else: r=s.prim()[0]
        while s.ac('::'): s.ty()
        return r
    def e(s,lim=0):
        if s.v() in('not','-','#') and s.k()!='str': o=s.nx(); l='('+o+' '+s.e(8)+')'
        else: l=s.simple()
        while s.v() in BIN and s.k()!='str' and BIN[s.v()]>lim:
            o=s.nx(); r=s.e(BIN[o]-(1 if o in('^','..') else 0)); l='__cat('+l+', '+r+')' if o=='..' else '('+l+' '+o+' '+r+')'
        return l
    def tab(s):
        s.ex('{');o=[]
        while not s.ac('}'):
            if s.v()=='[': s.nx();k=s.e();s.ex(']');s.ex('=');o.append('['+k+']='+s.e())
            elif s.k()=='name' and s.v(1)=='=': k=s.nx();s.nx();o.append(k+'='+s.e())
            else: o.append(s.e())
            if not(s.ac(',') or s.ac(';')): s.ex('}');break
        return '{'+', '.join(o)+'}'
    def fbody(s):
        s.ex('(');a=[]
        while not s.ac(')'):
            a.append(s.nx() if s.v()=='...' else s.nm())
            if s.ac(':'): s.ty()
            if not s.ac(','): s.ex(')');break
        if s.ac(':'): s.ty()
        lc,va=s.lc,s.va;s.lc=[];s.va='...' in a;b=s.block();s.lc,s.va=lc,va;s.ex('end')
        return '('+', '.join(a)+')'+b+' end'
    def loop(s):
        s.lc.append(0);b=s.block();c=s.lc.pop()
        return b if not c else ' do '+b+' end ::cont::'
    END=('end','else','elseif','until','<eof>')
    def block(s):
        o=''
        while s.v() not in s.END:
            ln=s.t[s.i][2]
            if ln>s.line: o+='\n'*(ln-s.line); s.line=ln
            last=s.v() in('return','break','continue')
            o+=' '+s.st(); s.ac(';')
            if last and s.v() not in s.END: s.err('after return')
        return o
    def st(s):
        v=s.v()
        if v=='export' : s.nx(); v=s.v()
        if v=='type' and s.k(1)=='name': s.nx();s.nm();s.ex('=');s.ty();return ''
        if v=='local':
            s.nx()
            if s.ac('function'): return 'local function '+s.nm()+s.fbody()
            n=[]
            while True:
                n.append(s.nm())
                if s.ac(':'): s.ty()
                if not s.ac(','): break
            return 'local '+','.join(n)+('='+s.el() if s.ac('=') else '')+';'
        if v=='function':
            s.nx();n=s.nm()
            while s.v() in('.',':'): n+=s.nx()+s.nm()
            return 'function '+n+s.fbody()
        if v=='if':
            s.nx();o='if '+s.e();s.ex('then');o+=' then'+s.block()
            while s.ac('elseif'): o+=' elseif '+s.e();s.ex('then');o+=' then'+s.block()
            if s.ac('else'): o+=' else'+s.block()
            s.ex('end');return o+' end'
        if v=='do': s.nx();o='do'+s.block()+' end';s.ex('end');return o
        if v=='while': s.nx();o='while '+s.e();s.ex('do');o+=' do'+s.loop()+' end';s.ex('end');return o
        if v=='repeat': s.nx();o='repeat'+s.block();s.ex('until');return o+' until '+s.e()
        if v=='for':
            s.nx();n=[s.nm()]
            if s.ac('='): o='for '+n[0]+'='+s.el()
            else:
                if s.ac(':'): s.ty()
                while s.ac(','): n.append(s.nm())
                s.ex('in');o='for '+','.join(n)+' in __iter('+s.el()+')'
            s.ex('do');o+=' do'+s.loop()+' end';s.ex('end');return o
        if v=='return': s.nx();return 'return '+(s.el() if s.v() not in s.END+(';',) else '')
        if v=='break': s.nx();return 'break'
        if v=='continue': s.nx();s.lc[-1]=1;return 'goto cont'
        e,call=s.prim()
        if s.v() in('+=','-=','*=','/=','..=','^=','%=','//='):
            o=s.nx()[:-1]; return f'{e}=__cat({e},{s.e()});' if o=='..' else f'{e}={e}{o}({s.e()});'
        if call: return e+';'
        l=[e]
        while s.ac(','): l.append(s.prim()[0])
        s.ex('=');return ','.join(l)+'='+s.el()+';'
    def el(s):
        a=[s.e()]
        while s.ac(','): a.append(s.e())
        return ','.join(a)
def translate(src,name):
    p=P(src,name);o=p.block()
    if p.k()!='eof': p.err('eof')
    return o
