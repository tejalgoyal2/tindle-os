# names a page gives its own meaning although Page (or KOReader's widgets) already uses them
import re,glob,sys
import os
A=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../tindle.koplugin/app/')
page=open(A+'page.lua').read()
meth=set(re.findall(r'function Page[:.](\w+)',page)); field=set(re.findall(r'self\.(\w+)\s*(?:,[^=\n]*)?=[^=]',page))|{'app','place','lift','tall','deep','bb','hits','W','H','M','dimen','broken','SKY'}
over={'setup','compose','tapped','held','swiped','back','init','onTap','onSwipe','onMultiswipe','onTwoFingerSwipe','onCloseWidget','refreshStatus','cover','band','onHold','handleEvent','minute','still','onShow','shut','draw','paintTo','refresh'}
bad=0
for f in sorted(glob.glob(A+'*.lua')):
    s=open(f).read(); m=re.search(r'local (\w+) = (?:Page|Rows):extend',s)
    if not m: continue
    c=m.group(1); own=set(re.findall(r'function %s[:.](\w+)'%c,s)); sets=set(re.findall(r'self\.(\w+)(?:\s*,\s*self\.\w+)*\s*=[^=]',s))|set(re.findall(r'(\w+)\s*=',re.search(r':extend\{(.*?)\}',s).group(1)))
    for n in (own&field)|(sets&meth)|((own&meth)-over): print(f.split('/')[-1],'reuses',n); bad=1
sys.exit(bad)
