#!/usr/bin/env python3
"""5.5: sinh WidgetThemeMap.kt từ các layout widget.

Mỗi view có nền / màu chữ lấy từ @color/widget_* hoặc @drawable/widget_*_bg
được gán một id (nếu chưa có) và một vai trò màu, để WidgetTheme.kt tô lại
theo màu app trên Android 12+. Chạy lại sau khi sửa layout widget:
    python3 tool/gen_widget_theme.py
"""
import os, re, sys

ROOT = os.path.join(os.path.dirname(__file__), '..', 'android', 'app', 'src', 'main')
LAYOUT = os.path.join(ROOT, 'res', 'layout')
OUT = os.path.join(ROOT, 'kotlin', 'com', 'appremind', 'app_remind', 'WidgetThemeMap.kt')
BG = {'widget_bg': 'bg', 'widget_row_bg': 'row', 'widget_pill': 'accent', 'widget_tile_bg': 'tile'}
TEXT = {'widget_text': 'text', 'widget_subtle': 'subtle', 'widget_accent': 'accent',
        'widget_on_accent': 'onAccent', 'widget_tile': 'tile', 'widget_on_tile': 'onTile',
        'widget_bg': 'bg', 'widget_row': 'row'}

entries = {}
for name in sorted(os.listdir(LAYOUT)):
    if not (name.startswith('widget_') and name.endswith('.xml')):
        continue
    path = os.path.join(LAYOUT, name)
    src = open(path, encoding='utf-8').read()
    base = name[:-4]
    out, n, items = [], 0, []
    # Tách từng thẻ mở <Tag ... > (kể cả tự đóng).
    pos = 0
    for m in re.finditer(r'<([A-Za-z][\w.]*)(\s[^<>]*?)(/?)>', src):
        out.append(src[pos:m.start()])
        tag, attrs, close = m.group(1), m.group(2), m.group(3)
        bg = re.search(r'android:background="@(?:drawable|color)/(widget_[a-z_]+)"', attrs)
        tc = re.search(r'android:textColor="@color/(widget_[a-z_]+)"', attrs)
        roles = []
        if bg and bg.group(1) in BG:
            roles.append(('bg', BG[bg.group(1)]))
        elif bg and bg.group(1) in TEXT:
            roles.append(('bgc', TEXT[bg.group(1)]))
        if tc and tc.group(1) in TEXT:
            roles.append(('text', TEXT[tc.group(1)]))
        if roles:
            idm = re.search(r'android:id="@\+id/([a-z0-9_]+)"', attrs)
            if idm:
                vid = idm.group(1)
            else:
                n += 1
                vid = f'{base}_c{n}'
                attrs = re.sub(r'^(\s+)', lambda s: f'{s.group(1)}android:id="@+id/{vid}"{s.group(1)}', attrs, count=1)
            for kind, role in roles:
                items.append((vid, kind, role))
        out.append(f'<{tag}{attrs}{close}>')
        pos = m.end()
    out.append(src[pos:])
    new = ''.join(out)
    if new != src:
        open(path, 'w', encoding='utf-8').write(new)
    entries[base] = items

lines = [
    'package com.appremind.app_remind',
    '',
    '// TỰ SINH bởi tool/gen_widget_theme.py. Đừng sửa tay: sửa layout rồi chạy lại.',
    '',
    'object WidgetThemeMap {',
    '    /** layout -> danh sách (id view, kiểu: bg = nền bo góc, bgc = nền màu, text = màu chữ, vai trò màu). */',
    '    val byLayout: Map<Int, List<Triple<Int, String, String>>> = mapOf(',
]
for base, items in entries.items():
    if not items:
        continue
    lines.append(f'        R.layout.{base} to listOf(')
    for vid, kind, role in items:
        lines.append(f'            Triple(R.id.{vid}, "{kind}", "{role}"),')
    lines.append('        ),')
lines += ['    )', '}', '']
open(OUT, 'w', encoding='utf-8').write('\n'.join(lines))
print('\n'.join(f'{k}: {len(v)}' for k, v in entries.items()))
