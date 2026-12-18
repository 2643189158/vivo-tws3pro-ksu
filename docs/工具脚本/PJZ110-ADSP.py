"""PJZ110 aptX Adaptive R3. Run with adb root shell access and hardware offload active.
python PJZ110-ADSP.py --samples 3
python PJZ110-ADSP.py --file ordered.txt
"""
import argparse, collections, pathlib, re, subprocess, time
CAPTURE = r"""set -eu
! pidof diag_mdlog >/dev/null || exit 3
dir=$(mktemp -d /dev/twsad.XXXXXX)
trap 'rm -f "$dir/out"/diag_log_adsp_*.qmdl "$dir/out/diag_qsr4_guid_list.xml" "$dir/audio.cfg"; rmdir "$dir/out" "$dir"' EXIT
mkdir -m 700 "$dir/out" && chown shell:shell "$dir/out" && chmod 711 "$dir"
 echo fV0ENCFLIQAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAlTB+ | base64 -d > "$dir/audio.cfg" || exit 1
 chmod 644 "$dir/audio.cfg"
 timeout -s INT -k 6 2 /vendor/bin/diag_mdlog -p 4 -f "$dir/audio.cfg" -o "$dir/out" -c -s 4 -n 2 >/dev/null 2>&1 || :
strings "$dir/out"/diag_log_adsp_*.qmdl|grep -iE "^[A-Za-z ]+- |rate|bit/s|bps|APTX|bit.?rate|kbps|bps |HQ State|Packet- #|Channels- |Split-TX|Interval- |Size- "
"""

def parse(data):
    pending = None
    frames = collections.Counter()
    packets = collections.Counter()
    candidates = set()
    last = None
    for line in data.splitlines():
        line = line.strip()
        match = re.search(r'APTX_ADAPTIVE3_ENC: Packet type is (\d+)\.',line)
        if match:
            packets[match[1]] += 1
        if re.search(r'bit[ _-]?rate|[kmg]?bps\b|bit/s|SetBitRate',line,re.I):
            candidates.add(line[:220])
        if re.fullmatch(r'Packet- #\d+', line):
            pending = {}
        elif pending is not None:
            key, _, value = line.partition('- ')
            pending[key] = value
            if key == 'Split-TX':
                state = pending.get('HQ State','')
                if value == '1' and pending.get('Channels') == '2' and re.fullmatch(r'STATE_ENCLEVEL_[1-5](_[A-Z0-9_]+)?',state):
                    last = state
                    frames[state] += 1
                pending = None
    print('Last HQ state:',last or 'unavailable','| frames:',dict(frames),'| packet types:',dict(packets))
    print('Raw rate-related lines (unverified, may include targets):',len(candidates))
    for line in sorted(candidates)[:12]:
        print(line)

def shell(cmd):
    return subprocess.check_output(['adb','shell',cmd],timeout=20).decode(errors='replace').strip()

def live():
    if shell('getprop ro.product.model') != 'PJZ110':
        raise SystemExit('Expected PJZ110')
    directory = shell('mktemp -d /data/local/tmp/twsrate.XXXXXX')
    if not re.fullmatch(r'/data/local/tmp/twsrate\.\w{6}',directory):
        raise SystemExit('No temporary directory')
    try:
        subprocess.run(['adb','shell','-T',f'cat > {directory}/sample.sh'],input=CAPTURE.encode(),check=True,timeout=10)
        parse(shell(f'sh {directory}/sample.sh'))
    finally:
        shell(f'rm -f {directory}/sample.sh; rmdir {directory}')

if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--file',type=pathlib.Path)
    parser.add_argument('--samples',type=int,choices=range(1,11),default=1)
    args=parser.parse_args()
    if args.file:
        b=args.file.read_bytes()
        parse(b.decode('utf16' if b.startswith(b'\xff\xfe') else 'utf-8-sig',errors='replace'))
    else:
        for i in range(args.samples):
            print(time.strftime('%H:%M:%S'),flush=True)
            live()
