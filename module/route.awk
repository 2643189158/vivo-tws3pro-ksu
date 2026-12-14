# Keep only the audio capabilities and current LE timing, never names or full addresses.
function suffix(addr){return tolower(substr(addr,length(addr)-4))}
function field(line,key){sub(".*" key ":","",line); sub("[(,}].*","",line);return line}
/^  === A2dpStateMachine for /{addr=suffix($4); caps=0}
# Some builds put the address after "for" in field four.
/mCodecsSelectableCapabilities:/{caps=1;next}
caps && /^ +\{codecName:/{
 name=field($0,"codecName");gsub(/ /,"_",name)
 print "cap",addr,field($0,"mCodecType"),field($0,"mSampleRate"),name >out
 next
}
{caps=0}
/^    mActiveAudioOutDevice:/ {outputKey=suffix($2);print $0 >activefile}
/Group \(gID\):/ {use=($0~/Active \(confirmed\)/)}
use && /Current state:/ {playing=($3=="STREAMING"); idle=($3=="IDLE" && /target state: IDLE/ && /cig state: NONE/)}
END{if(idle && outputKey~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/)print "idle-le",outputKey >out}
use && /Presentation delay for playback/ {delay=$(NF-1)}
use && /true +sink +[0-9].*STREAMING.*CONNECTED.*CONFIGURED/{if(n && oct!=$7)bad=1;n++;oct=$7}
/SDU Interval:/ {if(interval && interval!=$3)bad=1;interval=$3;ni++}
END{if(playing && n && n==ni && !bad && interval>0 && oct>0)print "live",outputKey,oct,interval,delay+0,n >out}
BEGIN{printf "" >out;printf "" >activefile}
