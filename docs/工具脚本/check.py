from androguard.core.dex import DEX
from loguru import logger
logger.remove()
def methods(p):
 d=DEX(open(p,'rb').read())
 return {(c.get_name().split('/')[-1],m.get_name(),m.get_descriptor()):[(i.get_name(),i.get_output()) for i in m.get_instructions()] for c in d.get_classes() for m in c.get_methods() if m.get_code()}
a,b=map(methods,['module/payload/bootstrap.dex','route-dex/classes.dex'])
import difflib
for k in a.keys()|b.keys():
 if a.get(k)!=b.get(k):
  print(k[:2],list(difflib.unified_diff(list(map(str,a.get(k,[]))),list(map(str,b.get(k,[]))),n=0))[2:9])
