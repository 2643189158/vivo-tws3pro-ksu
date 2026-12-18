package org.local.vivotws.ksu;

import java.io.DataInputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.util.LinkedHashSet;

/** Empty-payload, paired-media GETs only. No arbitrary command interface. */
final class EarbudReadback {
    static final int VENDOR=27, CODEC=604, INDEX=599, CONFIG=600;
    static boolean supported(String name) {
        return "vivo TWS 3 Pro".equalsIgnoreCase(name) || "DPD2206A".equalsIgnoreCase(name);
    }
    static int[] queries() {
        LinkedHashSet<Integer> list=new LinkedHashSet<>();
        list.add(519);list.add(521);
        for(int c:EarbudFacts.queries())list.add(c);
        for(int c:EarbudControls.queries())list.add(c);
        list.add(544);
        for(int c:new int[]{CODEC,CONFIG,INDEX})list.add(c);
        int[] out=new int[list.size()];int i=0;for(int c:list)out[i++]=c;
        return out;
    }
    static boolean permitted(int cmd) {
        switch(cmd){
            case 604: case 600: case 599: case 519: case 521: case 525: case 562:
            case 588: case 585: case 569: case 544: return true;
            default: return false;
        }
    }
    static byte[] request(int cmd) {
        if(!permitted(cmd))throw new IllegalArgumentException("unsupported GET");
        return new byte[]{-1,1,0,0,0,VENDOR,(byte)(cmd>>8),(byte)cmd};
    }
    static String parse(int cmd,byte[] p) {
        if(!permitted(cmd)||p==null||p.length<1||p[0]!=0)return null;
        if(cmd==CODEC||cmd==INDEX||cmd==CONFIG) {
            if(p.length!=2 || (p[1]&255)==255)return null;
            return (cmd==CODEC?"codec ":cmd==INDEX?"index ":"config ")+(p[1]&255);
        }
        if(cmd==519) {
            if(p.length!=5)return null;
            int l=p[1]&255,r=p[2]&255,b=p[3]&255;
            if((l>100&&l!=255)||(r>100&&r!=255)||(b>100&&b!=255)||(l==255&&r==255&&b==255))return null;
            return "battery "+(l==255?-1:l)+" "+(r==255?-1:r)+" "+(b==255?-1:b);
        }
        if(cmd==521 && (p.length!=11 || ((p[7]&255)!=64&&(p[7]&255)!=65)))return null;
        if(cmd==544)return p.length==2&&(p[1]==0||p[1]==1)?"ring "+p[1]:null;
        String r=EarbudFacts.parse(cmd,p);
        if(r==null)r=EarbudControls.parse(cmd,p);
        if(r==null||r.length()>120||!r.matches("[a-z]+ [-0-9, ]+"))return null;
        return r;
    }
    static String response(int cmd,DataInputStream in)throws IOException {
        if(!permitted(cmd))throw new IOException("GET not allowed");
        // One complete frame; caller has a connection deadline and a frame limit.
        if(in.readUnsignedByte()!=255)return null;
        int ver=in.readUnsignedByte(),flags=in.readUnsignedByte();
        int len=(flags&2)==0?in.readUnsignedByte():in.readUnsignedShort();
        if(len>4096)throw new IOException("oversize");
        int vendor=in.readUnsignedShort(),reply=in.readUnsignedShort();
        byte[] body=new byte[len];in.readFully(body);
        if((flags&1)!=0)in.readUnsignedByte();
        // Unknown flags, checksum variants, unsolicited traffic or echoes never
        // become an accepted sample, even if the first byte looks successful.
        if(ver!=3||(flags&~2)!=0||vendor!=VENDOR||reply!=(0x8000|cmd))return null;
        if(body.length==0)return "invalid "+cmd+" 0";
        if(body[0]!=0)return "rejected "+cmd+" "+(body[0]&255);
        String result=parse(cmd,body);
        return result!=null?result:"invalid "+cmd+" "+len;
    }
}