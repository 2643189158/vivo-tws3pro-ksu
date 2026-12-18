# Keep only the audio capabilities and current LE timing, never names or full addresses.
function suffix(addr){return tolower(substr(addr,length(addr)-4))}
function field(line,key){sub(".*" key ":","",line); sub("[(,}].*","",line);return line}
/^  === A2dpStateMachine for /{addr=suffix($4); caps=0}
# Some builds put the address after "for" in field four.
/^  === A2dpStateMachine for /{checking=1}
/^Profile:/{checking=0}
checking && /^    mConnectionState: STATE_CONNECTED,/ {print "a2dp-connected",addr >out;checking=0}
profile=="A2dpService" && /^    mCodecConfig:/ {
 v=tolower(field($0,"codecName"));gsub(/[- _]/,"",v)
 if(v=="aptxadaptive")v="adaptive"
 if(v~/^(adaptive|aac|sbc)$/)print "classic-codec",addr,v >out
}
/mCodecsSelectableCapabilities:/{caps=1;next}
caps && /^ +\{codecName:/{
 name=field($0,"codecName");gsub(/ /,"_",name)
 print "cap",addr,field($0,"mCodecType"),field($0,"mSampleRate"),name >out
 next
}
{caps=0}
# Only explicit LE profile state for the exact redacted device suffix.
# Physical LE ACL and active group are separate signals.
/^Profile:/{profile=$2;lepeer=""}
profile=="LeAudioService" && /^ *mDevice:/ {lepeer=suffix($2)}
profile=="LeAudioService" && /^ *StateMachine: name=LeAudioStateMachine state=Connected([[:space:]]|$)/ && lepeer~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/ {print "le-profile",lepeer >out}
/^    mActiveAudioOutDevice:/ {outputKey=suffix($2);print $0 >activefile}
/currentlyActiveGroupId:/ {gid=$2;havegid=1}
/Group \(gID\):/ {
 use=($0~/Active \(confirmed\)/ && (!havegid || ($0 ~ ("gID\\): " gid ","))))
 if(use)groups++
}
use && /Stream config:/ {lc3=(tolower($0)~/(^|[^a-z0-9])lc3([^a-z0-9]|$)/)}
use && /Current state:/ {playing=($3=="STREAMING"); idle=($3=="IDLE" && /target state: IDLE/ && /cig state: NONE/)}
END{if(idle && outputKey~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/)print "idle-le",outputKey >out}
use && /Presentation delay for playback/ {delay=$(NF-1)}
use && /true[[:space:]]+sink[[:space:]]+[0-9].*[[:space:]]STREAMING[[:space:]].*[[:space:]]CONNECTED[[:space:]].*[[:space:]]CONFIGURED[[:space:]]/{if(n && oct!=$7)bad=1;n++;oct=$7}
use && /SDU Interval:/ {if(interval && interval!=$3)bad=1;interval=$3;ni++}
END{if(groups==1 && lc3 && playing && n && n==ni && !bad && interval>0 && oct>0)print "live",outputKey,oct,interval,delay+0,n >out}
BEGIN{printf "" >out;printf "" >activefile}
