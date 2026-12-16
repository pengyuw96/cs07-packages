from pathlib import Path
import hashlib, re, shutil, os

src = Path('incoming')
dest = Path('packages/aarch64_cortex-a53')
state = Path('state')
wanted = [line.split()[1] for line in Path('ci/packages.txt').read_text().splitlines()]
files = {}
for line in (src/'SHA256SUMS').read_text().splitlines():
    digest, name = line.split()
    if not re.fullmatch(r'[A-Za-z0-9._+~-]+\.apk', name) or name in files:
        raise ValueError(name)
    path = src/name
    if path.is_symlink() or not 0 < path.stat().st_size < 95*1024**2:
        raise ValueError(name)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(name)
    files[name] = digest
for pkg in wanted:
    if sum(bool(re.match(re.escape(pkg)+r'-[0-9]', n)) for n in files) != 1:
        raise ValueError(pkg)
if not any(n.startswith('luci-i18n-') for n in files):
    raise ValueError('Missing translations')
dest.mkdir(parents=True,exist_ok=True)
state.mkdir(exist_ok=True)
for old in dest.glob('*.apk'):
    if old.name not in files:
        old.unlink()
for name in files:
    shutil.copyfile(src/name, dest/name)
shutil.copyfile(src/'SHA256SUMS', dest/'SHA256SUMS')
for key in ['sources.txt','sdk.sum']:
    if (src/key).is_symlink(): raise ValueError(key)
    shutil.copyfile(src/key, state/key)
lines=['# CS-07 · aarch64_cortex-a53', '', f'{len(files)} 个 APK · [SHA256SUMS](SHA256SUMS) · [构建记录](https://github.com/pengyuw96/cs07-packages/actions/runs/'+os.environ['GITHUB_RUN_ID']+')', '', '| 下载 | 大小 |','| --- | ---: |']
for name in sorted(files):
    lines.append(f'| [{name}](https://raw.githubusercontent.com/pengyuw96/cs07-packages/main/packages/aarch64_cortex-a53/{name}) | {(dest/name).stat().st_size/1024:.1f} KiB |')
(dest/'README.md').write_text('\n'.join(lines)+'\n')
