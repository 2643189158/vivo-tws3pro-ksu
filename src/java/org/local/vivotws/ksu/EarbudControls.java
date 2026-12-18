package org.local.vivotws.ksu;

import java.util.Arrays;

/**
 * Device-side status, not proof that the Android renderer is active.
 * These are payload parsers only; the caller must verify vendor, target,
 * response type and model against its own active accessory session.
 */
final class EarbudControls {
    private EarbudControls() {}
    static final int DUAL = 588, DEVICES = 585, SPATIAL = 569, CUSTOM = 617;

    // DPD2206A (model 64/65) has audio_effect=1, not the custom EQ bit.
    // Do not issue 617 for those earbuds. Other models need identified features.
    static int[] queries() { return queries(1, 2, 1, false); }
    static int[] queries(int dual, int spatial, int audioEffect, boolean systemSpatial) {
        int[] q = new int[4]; int n = 0;
        if (dual > 0) { q[n++] = DUAL; q[n++] = DEVICES; }
        if (spatial > 0 && !systemSpatial) q[n++] = SPATIAL;
        if (audioEffect >= 0 && (audioEffect & 8) != 0) q[n++] = CUSTOM;
        return Arrays.copyOf(q, n);
    }
    static String parse(int cmd, byte[] p) {
        if (p == null || p.length < 2 || p[0] != 0) return null;
        int v = p[1] & 255;
        switch (cmd) {
            case DUAL: return p.length == 2 && v <= 1 ? "dual " + v : null;
            case SPATIAL: return p.length <= 3 && v <= 2 ? "spatial " + v : null;
            case DEVICES: return peers(p);
            case CUSTOM: return eq(p);
            default: return null;
        }
    }
    // The optional scene byte is not a second copy of the mode.
    static int parseScene(byte[] p) {
        return parse(SPATIAL, p) != null && p.length == 3 ? p[2] & 255 : -1;
    }
    // Neither device names nor persistent addresses leave this parser.
    private static String peers(byte[] p) {
        int n = p[1] & 255, off = 2, connected = 0, playing = 0;
        for (int i = 0; i < n; ++i) {
            if (p.length - off < 11) return null;
            int state = p[off + 9] & 255, nameLen = p[off + 10] & 255;
            if (state > 2 || nameLen > p.length - off - 11) return null;
            if (state >= 1) ++connected;
            if (state == 2) ++playing;
            off += 11 + nameLen;
        }
        if (off != p.length) return null;
        return "peers " + connected + "," + playing + "," + n;
    }
    // Send only aggregate counts across the diagnostics bridge. No preset
    // names, IDs or unsigned device data are treated as shell/UI fragments.
    private static String eq(byte[] p) {
        int n = p[1] & 255, off = 2;
        for (int i = 0; i < n; ++i) {
            if (p.length - off < 17) return null;
            int nameLen = p[off + 16] & 255;
            if (nameLen > p.length - off - 17) return null;
            off += 17 + nameLen;
        }
        return off == p.length ? "eq " + n : null;
    }
}