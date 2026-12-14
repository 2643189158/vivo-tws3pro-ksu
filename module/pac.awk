/ACL BR\/EDR:.*(vivo|iQOO|iqoo|VIVO)/ {if($0~/ LE:Y/) known[tolower(substr($1,13,5))]=1}
/^    mActiveAudioOutDevice: /{active=tolower(substr($2,13,5))}
/PACS \[/{sink=0;device=tolower(substr($0,index($0,"[")+13,5))}
/== Sink PACs:/{sink=1}
/== Source PACs:/{sink=0}
/CodecId \(Coding format:/{lc=($0~/Coding format: 0x06,/);rate=frame=chan=0}
/Supported Sampling Frequencies:/{rate=($0~/[ |]48[| ]/)}
/Supported Frame Durations:/{frame=(bytes==155?$0~/[ |]10[| ]/:$0~/7\.5/)}
/Supported Audio Channel Count:/{chan=($0~/[ |]1[ |]/)}
/Supported Octets Per Codec Frame:/{
 if(known[device] && active==device && sink && lc && rate && frame && chan && $(NF-2)+0<=bytes && $NF+0>=bytes) pass=1
}
END{exit !pass}
