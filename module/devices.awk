{
 s=tolower($0)
 if(s~/role_connection/ && s~/rfcomm/ && s~/00000837-d102-11e1-9b23-00025b00a5a5/){
   peer=tolower(substr($2,length($2)-4));slot=peer "/" $5
   if($3=="STATE_CONNECTED")spp[slot]=peer
   if($3=="STATE_DISCONNECTED")delete spp[slot]
 }
 if(s~/^profile:/)isA2dp=($2=="A2dpService")
 if(isA2dp && s~/^  mactivedevice: / && $2!="null"){media[tolower(substr($2,length($2)-4))]=1;occupied=1}
 if(s~/^    mactiveaudiooutdevice: / && $2!="null"){a=s;sub(/^.*mactiveaudiooutdevice: /,"",a);active[substr(a,13,5)]=1;occupied=1}
 if(s~/shim::acl peer:.* handle:.*teardown_time:/ && s!~/device_address/){
   sub(/^.*peer:/,"",s); k=substr(s,13,5); sub(/^.*teardown_time:/,"",s); event[k]=substr(s,1,23)
 }
 if(s~/acl br\/edr:[yn]/ && s~/(vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机)/){
   sub(/^[ \t]+/,"",s); k=substr(s,13,5)
   if(k~/^[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]$/) {state[k]=(s~/acl br\/edr:y/?"up":"down"); le[k]=(s~/ le:y/)}
 }
}
END{for(slot in spp)if(out!="")print "control",spp[slot] >out
for(k in state){
 status=(active[k]||media[k])?"up":(state[k]=="up"||le[k])?"link":"down"
 print k,status,event[k]
 if(out!="")print "acl-confirmed",k,(state[k]=="up"?"BR":"-"),(le[k]?"LE":"-") >out
 if(out!="" && status!="down")print "path",k,(state[k]=="up"?"BR":"-"),(le[k]?"LE":"-"),(active[k]?"LC3":media[k]?"A2DP":"pending"),(occupied?"busy":"idle") >out
}}
