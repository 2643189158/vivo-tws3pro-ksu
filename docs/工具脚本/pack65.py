from pathlib import Path
import zipfile, hashlib, shutil
root = Path('module')
shutil.copyfile('route-dex/classes.dex', root / 'payload/bootstrap.dex')
p = root / 'module.prop'
p.write_bytes(b'id=vivotws_ksu\nname=vivo / iQOO TWS for ColorOS 17\nversion=0.3.6-test\nversionCode=55\nauthor=local\ndescription=OriginOS headset controls, protocol memory, LE Audio guards and KernelSU WebUI. ARM64 Android 17.\n')
dest = Path('../../outputs/vivo-iqoo-coloros17-ksu-v0.3.6-test.zip')
with zipfile.ZipFile(dest, 'w', zipfile.ZIP_DEFLATED, compresslevel=2) as z:
    z.write('pair-reset.dex', 'pair-reset.dex')
    for f in root.rglob('*'):
        if f.is_file() and f.suffix != '.idsig':
            z.write(f, f.relative_to(root))
with zipfile.ZipFile(dest) as z:
    assert z.testzip() is None
    assert z.read('payload/bootstrap.dex') == Path('route-dex/classes.dex').read_bytes()
    names = set(z.namelist())
    assert {'webroot/index.html', 'diagnostics.sh', 'devices.awk', 'route.awk', 'pac.awk',
            'eligible.awk', 'lc3.sh', 'reconnect.sh', 'caseguard.sh', 'post-fs-data.sh',
            'le-probe.sh', 'le.sh',
            'payload/libcaseguard.so', 'payload/libvivotws_gate.so', 'payload/bridge.apk',
            'payload/origin.apk', 'payload/popup.apk'} <= names
    assert b'version=0.3.6-test' in z.read('module.prop')
    assert b'versionCode=55' in z.read('module.prop')
    print(dest, len(dest.read_bytes()), hashlib.sha256(dest.read_bytes()).hexdigest())
