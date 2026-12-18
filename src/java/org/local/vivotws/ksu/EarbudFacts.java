package org.local.vivotws.ksu;

/**
 * TWS 3 Pro: strictly read-only GAIA replies observed on DPD2206A.
 * The caller validates response bit, vendor, outstanding request, device and
 * session. payload[0] is the result code (not part of the version or mask).
 * Do not infer a set operation by subtracting 0x100 from the command.
 */
final class EarbudFacts {
    private EarbudFacts() {}
    private static final int VERSION = 521, EAR_STATE = 525, FIT_STATUS = 562;

    static int[] queries() { return new int[] { VERSION, EAR_STATE, FIT_STATUS }; }

    private static int sw(byte[] p, int i) {
        int raw = (p[i] & 255) * 256 + (p[i + 1] & 255);
        return raw == 0 || raw == 65535 ? -1 : raw;
    }

    static String parse(int cmd, byte[] p) {
        if (p == null || p.length < 2 || p[0] != 0) return null;
        switch (cmd) {
            case VERSION: {
                // EarbudInfoFetcher: 521 uses 1-byte model (630 is different).
                if (p.length != 11) return null;
                int left = sw(p, 1), right = sw(p, 4);
                int box = p[8] & 255;
                if (box == 0 || box == 255) box = -1;
                if (left < 0 && right < 0 && box < 0) return null;
                return "fw " + left + " " + right + " " + box;
            }
            case EAR_STATE: {
                // ANCControlManager interprets bits 2/3 as left/right in-ear.
                // Bits 0/1 describe other state, not the wear detector.
                if (p.length != 2 || (p[1] & 0xf0) != 0) return null;
                return "wear " + ((p[1] >> 2) & 1) + " " + ((p[1] >> 3) & 1);
            }
            case FIT_STATUS: {
                // Feed only completed results to verdict UI. In state 3 byte 2
                // is a test-control field, not a verdict. No test is started.
                if (p.length != 5) return null;
                int status = p[1] & 255;
                if (status == 0 || status == 3) return "fit " + status + " -1 -1";
                if (status != 2 || p[2] == -1 || p[3] == -1) return null;
                return "fit 2 " + (p[2] == 0 ? 0 : 1) + " " + (p[3] == 0 ? 0 : 1);
            }
            default: return null;
        }
    }
}

