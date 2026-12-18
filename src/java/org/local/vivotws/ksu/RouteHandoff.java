package org.local.vivotws.ksu;

/**
 * A single, media-only handoff. All timestamps are elapsed milliseconds.
 * No Android dependencies: the same state machine runs in the desktop tests.
 * An ACTIVE_DEVICE_CHANGED broadcast is a wakeup, not evidence of a player.
 */
final class RouteHandoff {
    static final int NONE=0, CLASSIC=2, LE=22, OTHER=-1, UNKNOWN=-2;
    static final int WAIT=0, VERIFIED=1, IDLE=2, UNKNOWN_OUTPUT=3, WRONG_OUTPUT=4, YIELD=5;
    static final long PORT_SETTLE_MS=180, IDLE_SETTLE_MS=700, OUTPUT_WAIT_MS=5000;
    static final long PENDING_MAX_MS=5000;
    private long selectedAt=-1, portAt=-1, wrongAt=-1;
    private boolean musicSeen;
    private String pending;
    private boolean pendingAuto;
    private long pendingAt;
    private int expected;

    void begin(boolean wantLe, boolean playing) {
        expected=wantLe?LE:CLASSIC;
        musicSeen=playing;
        resetSamples();
    }
    void resetSamples() { selectedAt=portAt=wrongAt=-1; }
    int expected(){return expected;}

    // Only the latest explicit choice for this same device survives a transition.
    void queue(String key, boolean auto, long now) {
        pending=key; pendingAuto=auto; pendingAt=now;
    }
    void clearQueue() {pending=null;}
    static final class Choice {
        final String key;
        final boolean automatic;
        Choice(String k, boolean a){key=k;automatic=a;}
    }
    Choice take(long now) {
        String key=pending;
        clearQueue();
        return key!=null && now>=pendingAt && now-pendingAt<=PENDING_MAX_MS
                ?new Choice(key,pendingAuto):null;
    }
    int observe(long now, boolean selected, boolean music, int port) {
        if (port==OTHER) return YIELD;
        if (music || port==CLASSIC || port==LE) musicSeen=true;
        if (!selected) { resetSamples(); return WAIT; }
        if (selectedAt<0) selectedAt=now;
        if (port==expected && music) {
            wrongAt=-1;
            if (portAt<0) portAt=now;
            return now-portAt>=PORT_SETTLE_MS ? VERIFIED : WAIT;
        }
        portAt=-1;
        if (music && (port==CLASSIC || port==LE)) {
            if (wrongAt<0) wrongAt=now;
            return now-wrongAt>=OUTPUT_WAIT_MS ? WRONG_OUTPUT : WAIT;
        }
        wrongAt=-1;
        if (!musicSeen && !music && port==NONE && now-selectedAt>=IDLE_SETTLE_MS)
            return IDLE;
        // An anonymised port, a user pause or an unobservable player is not
        // proof of failure. Do not bounce the route or report playback success.
        return now-selectedAt>=OUTPUT_WAIT_MS ? UNKNOWN_OUTPUT : WAIT;
    }
    static int merge(int current,int probe) {
        if(current==OTHER||probe==OTHER)return OTHER;
        if(current==NONE)return probe;
        if(probe==NONE||current==probe)return current;
        return UNKNOWN;
    }
    static int classify(boolean active, boolean media, int type, String address, String target) {
        if(!active||!media)return NONE;
        if(type!=CLASSIC&&type!=LE)return type==OTHER?OTHER:UNKNOWN;
        if(address==null || address.isEmpty() || "02:00:00:00:00:00".equals(address)
                || "00:00:00:00:00:00".equals(address))return UNKNOWN;
        if(target==null||!target.equalsIgnoreCase(address))return OTHER;
        return type;
    }
}
