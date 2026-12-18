#!/usr/bin/env python3
"""把 module/ 目录打成 KernelSU 可刷入的 zip。

用法：
    python tools/pack.py --pair-reset /path/to/pair-reset.dex --out build

前置：module/payload/ 下需自备二进制（见 README「构建」），这些不进 git。
版本号从 module/module.prop 的 version= 读取，包名随之生成。
"""
import argparse
import hashlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "module"
REQUIRED = [
    "bridge.apk", "popup.apk", "origin.apk", "device.dcpkg", "bootstrap.dex",
    "injector", "libcaseguard.so", "libdexkit.so", "libvivotws_ksu.so",
    "initial.preferences_pb",
]


def module_version() -> str:
    for line in (MODULE / "module.prop").read_text(encoding="utf-8").splitlines():
        if line.startswith("version="):
            return line.split("=", 1)[1].strip()
    raise SystemExit("module.prop 缺少 version=")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--pair-reset", help="配对重置 dex，作为 zip 根目录条目一起打入")
    ap.add_argument("--out", default="build", help="输出目录")
    args = ap.parse_args()

    missing = [name for name in REQUIRED if not (MODULE / "payload" / name).is_file()]
    if missing:
        raise SystemExit("payload 缺文件：" + "、".join(missing))

    version = module_version()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    dest = out / f"vivo-iqoo-coloros17-ksu-v{version}.zip"

    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=2) as z:
        if args.pair_reset:
            z.write(args.pair_reset, "pair-reset.dex")
        for f in sorted(MODULE.rglob("*")):
            if f.is_file() and f.suffix != ".idsig":
                z.write(f, f.relative_to(MODULE))

    with zipfile.ZipFile(dest) as z:
        assert z.testzip() is None
        names = set(z.namelist())
        for need in ("module.prop", "payload/bootstrap.dex", "webroot/index.html"):
            assert need in names, need
        digest = hashlib.sha256(dest.read_bytes()).hexdigest()

    print(dest)
    print("sha256", digest)


if __name__ == "__main__":
    main()