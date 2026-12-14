function emit(){
 if(!ok || !bond || length(addr)!=17 || addr !~ /^[a-f0-9:]+$/)return
 if(mode=="list") print addr, (le?"dual":"classic"), (ascs && pac?"ready":ascs?"partial":"missing")
}
function merged(  n,a,i,t){
 if(!target || written)return
 written=1
 n=split(extra,a," ")
 for(i=1;i<=n;i++){
  t=a[i]
  if(t!="1844" && t!="1846" && t!="184e" && t!="1850")continue
  t="0000" t "-0000-1000-8000-00805f9b34fb"
  if(!index(tolower(old),t))old=old t " "
 }
 print "ServiceLe = " old
}
/^\[/{
 emit();merged()
 addr=tolower(substr($0,2,length($0)-2))
 target=(mode=="merge" && addr==tolower(id))
 if(target)seen++
 ok=le=bond=ascs=pac=written=0;old=""
}
/^Name = /{ok=(tolower($0)~/^name = (vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机)/)}
/^LinkKey = /{bond=1}
/^LE_KEY_PENC = /{le=bond=1}
/^Service(Le)? = /{if(index(tolower($0),"0000184e-"))ascs=1;if(index(tolower($0),"00001850-"))pac=1}
mode=="merge"{
 if(target && /^ServiceLe = /){
  if(written)bad=1
  old=substr($0,13);if(length(old)&&substr(old,length(old))!=" ")old=old " "
  merged();next
 }
 print
}
END{emit();merged();if(mode=="merge" && (bad || seen!=1))exit 3}
