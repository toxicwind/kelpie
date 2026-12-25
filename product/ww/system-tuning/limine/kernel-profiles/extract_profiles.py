#!/usr/bin/env python3
"""One-shot: extract live /boot/limine.conf linux entries into first-class
kernel profile files under system-tuning/limine/kernel-profiles/.
Run once (2026-09-17). Afterwards profiles/ is the source of truth."""
import os

LP = os.path.dirname(os.path.abspath(__file__))
os.makedirs(LP + '/profiles', exist_ok=True)

lines = open('/boot/limine.conf').read().split('\n')
entries, cur = [], None
for l in lines:
    s = l.strip()
    if s.startswith('/') and not s.startswith('boot():'):
        if cur:
            entries.append(cur)
        cur = {'name': s, 'comment': '', 'kernel': '', 'cmdline': '', 'modules': []}
    elif cur and s:
        if s.startswith('comment:'):
            cur['comment'] = s[8:].strip()
        elif s.startswith('kernel_path:'):
            cur['kernel'] = s[12:].strip().replace('boot():/', '')
        elif s.startswith('cmdline:'):
            cur['cmdline'] = s[8:].strip()
        elif s.startswith('module_path:'):
            cur['modules'].append(s[12:].strip().replace('boot():/', ''))
if cur:
    entries.append(cur)
lx = [e for e in entries if e['cmdline']]
assert len(lx) == 5, f'expected 5 linux entries, got {len(lx)}'

toks = [e['cmdline'].split(' ') for e in lx]
base = toks[0]
for t in toks[1:]:
    i = 0
    while i < len(base) and i < len(t) and base[i] == t[i]:
        i += 1
    base = base[:i]
base_str = ' '.join(base)
print('BASE:', base_str[:80], '...')

with open(LP + '/base.cmdline', 'w') as f:
    f.write(base_str + '\n')

slugs = {'/CachyOS BORE - znver4 LLM': 'bore',
         '/CachyOS Main': 'main',
         '/CachyOS Main - NVreg bore opts (DP-1/DP-2 test)': 'main-nvreg',
         '/CachyOS Server': 'server',
         '/Backup - Original Server (madvise + quiet splash)': 'backup-server'}
order = []
for e in lx:
    slug = slugs[e['name']]
    order.append(slug)
    use_full = not e['cmdline'].startswith(base_str)
    extra = '' if use_full else e['cmdline'][len(base_str):].strip()
    name = e['name'].lstrip('/')
    prefix = '+' if name.startswith('+') else ''
    name = name.lstrip('+')
    body = (
        f"# kernel profile: {slug}\n"
        f"# extracted from live /boot/limine.conf 2026-09-17 - edit this file, then render.sh\n"
        f'ENTRY_NAME="{name}"\n'
        f'DIR_PREFIX="{prefix}"\n'
        f'COMMENT="{e["comment"]}"\n'
        f'KERNEL_IMAGE="{e["kernel"]}"\n'
        f'UCODE_IMAGE="{e["modules"][0]}"\n'
        f'INITRAMFS_IMAGE="{e["modules"][1]}"\n'
    )
    if use_full:
        body += f'CMDLINE_FULL="{e["cmdline"]}"\n'
    else:
        body += f'CMDLINE_EXTRA="{extra}"\n'
    with open(f'{LP}/profiles/{slug}.profile', 'w') as f:
        f.write(body)
    print('wrote', slug, 'FULL' if use_full else 'extra=%d chars' % len(extra))

with open(LP + '/order.txt', 'w') as f:
    f.write('\n'.join(order) + '\n')
print('order:', order)
