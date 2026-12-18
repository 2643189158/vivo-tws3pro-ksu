package org.local.vivotws.ksu;

/** Host capability rules only. A sample-rate preference is not evidence of lossless frames. */
final class CodecPlan {
    static boolean adaptive(String name){
        if(name==null)return false;
        String n=name.toLowerCase(java.util.Locale.ROOT).replaceAll("[^a-z0-9]","");
        return n.matches("aptxadaptive(r[0-9]+)?");
    }
    static int rate(int requested,int mask){
        if(requested!=1&&requested!=2)return 0;
        if((mask&requested)!=0)return requested;
        return (mask&2)!=0?2:0;
    }
    static int selectRate(boolean auto,int picked,int stored,int mask){
        if(!auto)return picked>0&&(mask&picked)==picked?picked:-1;
        return rate(stored,mask);
    }
    static int leSampleHz(int androidBit){
        switch(androidBit){
            case 1:return 8000; case 4:return 16000; case 16:return 24000;
            case 32:return 32000; case 64:return 44100; case 128:return 48000;
            default:return 0;
        }
    }
    static boolean defer(boolean sameAdaptive,boolean rolling,int actual,int desired,boolean playing){
        return sameAdaptive&&!rolling&&desired>0&&actual!=desired&&!playing;
    }
    static boolean mayResume(long age,boolean bonded,boolean sameTarget,boolean playing,
                             boolean normal,boolean busy,boolean sameChoice){
        return age>=0&&age<=300000&&bonded&&sameTarget&&playing&&normal&&!busy&&sameChoice;
    }
}
