"""Regenerate LibCUI from the pinned checkout: python3 tools/generate.py lib/cui-native."""
import json
from pathlib import Path
import re
import subprocess
import sys

include = Path(sys.argv[1]) / 'include'
args = ['clang', '-I', str(include), '-x', 'c', '-Xclang', '-ast-dump=json',
        '-fsyntax-only', '-include', 'cui/cui_app.h', '-include', 'cui/cui_render.h', '-']
nodes = json.loads(subprocess.check_output(args, input=b''))['inner']
primitive = {'void': 'Void', 'int': 'LibC::Int', 'unsigned int': 'LibC::UInt',
             'float': 'Float32', 'double': 'Float64', '_Bool': 'Bool',
             'char': 'UInt8', 'unsigned char': 'UInt8', 'size_t': 'LibC::SizeT',
             'uintptr_t': 'LibC::SizeT', 'unsigned long': 'LibC::ULong'}


def camel(s):
    return ''.join(w.capitalize() for w in s.split('_'))


def typ(s):
    s = re.sub(r'\b(const|struct|enum|union)\b', '', s).strip()
    if '(*)' in s:
        ret, params = s.split('(*)')
        params = params[1:-1]
        args = '' if params == 'void' else ', '.join(map(typ, params.split(',')))
        return f'({args} -> {typ(ret)})'
    if '[' in s:
        dims = re.findall(r'\[\d+\]', s)
        return typ(s.split('[')[0]) + ''.join(reversed(dims))
    if s.endswith('*'):
        return typ(s[:-1]) + '*'
    if s.startswith('cui_'):
        return camel(s[4:])
    if re.fullmatch(r'u?int\d+_t', s):
        return s[:-2].replace('uint', 'UInt').replace('int', 'Int')
    return primitive[s]


# Start each group at a declaration, not a header line number. Keep header order.
groups = {
    'Ctx': 'core',
    'MouseButton': 'input',
    'Shadow': 'theme_and_fonts',
    'SizeKind': 'layout',
    'TextAlign': 'controls',
    'TabsVariant': 'navigation_and_overlays',
    'Tone': 'feedback',
    'TreeOpts': 'tables_and_charts',
    'ImageOpts': 'images',
    'Command': 'actions',
    'GridColumn': 'data_grid',
    'PathBarOpts': 'files',
    'CodeOpts': 'code_and_diff',
    'ChatOpts': 'chat_and_carousels',
    'HeatmapOpts': 'visualizations',
    'TextFxOpts': 'effects_and_media',
    'ReasoningOpts': 'assistant_and_voice',
    'KanbanMove': 'planning',
    'HoverCardOpts': 'disclosures',
    'MultiSelectOpts': 'pickers_and_inputs',
    'NodeView': 'nodes_and_boards',
    'MenuBarOpts': 'workspace',
    'LogLevel': 'developer_tools',
    'CurveMode': 'creative_controls',
    'TimelineRuler': 'timeline',
    'KvPair': 'project_tools',
    'NetRequest': 'tracing_and_testing',
    'HttpMethod': 'api_and_monitoring',
    'AxisUnits': 'instruments',
    'FormatAlign': 'formatting_and_collaboration',
    'Corners': 'drawing',
    'App': 'app',
    'SwFormat': 'renderers',
}
lines = []
records = {n['name'] for n in nodes if n.get('completeDefinition') and 'name' in n}
for node in nodes:
    name = node.get('name', '')
    kind = node['kind']
    inner = node.get('inner', [])
    if kind == 'EnumDecl' and not name and inner and inner[0].get('name', '').startswith('CUI_'):
        pass
    elif not name.startswith('cui_'):
        continue
    if kind == 'EnumDecl':
        names = [e['name'][4:] for e in inner]
        prefix = ''
        while all(s.startswith(prefix + names[0][len(prefix):].split('_')[0] + '_') for s in names):
            prefix += names[0][len(prefix):].split('_')[0] + '_'
        if name:
            lines.append('enum ' + typ(name))
        value = -1
        for key, entry in zip(names, inner):
            value += 1
            for child in entry.get('inner', []):
                while child['kind'] == 'ImplicitCastExpr':
                    child = child['inner'][0]
                if child['kind'] == 'ConstantExpr':
                    value = int(child['value'])
            member = camel(key[len(prefix):]) if name else key
            if member[0].isdigit():
                member = 'N' + member
            lines.append(f'{member} = {value}')
        if name:
            lines.append('end')
    elif kind == 'TypedefDecl':
        target = node['type']['qualType']
        if typ(name) != typ(target):
            lines.append(f'alias {typ(name)} = {typ(target)}')
    elif kind == 'RecordDecl':
        if name not in records:
            lines.append(f'type {typ(name)} = Void')
        elif node.get('completeDefinition'):
            lines.append(node['tagUsed'] + ' ' + typ(name))
            for field in inner:
                if field['kind'] == 'FieldDecl':
                    assert not field.get('isBitfield')
                    key = field['name']
                    if key == '_' or key in ('end', 'out', 'in', 'type', 'fun', 'class', 'def', 'alias', 'select', 'next', 'begin'):
                        key += '_'
                    lines.append(key + ' : ' + typ(field['type']['qualType']))
            lines.append('end')
    elif kind == 'FunctionDecl':
        # va_list is target-specific; bind the corresponding variadic entry instead.
        if 'va_list' in node['type']['qualType'] or name.startswith('cui_gpu_'):
            continue
        ret = typ(node['type']['qualType'].split('(')[0])
        params = [typ(p['type']['qualType']) for p in inner if p['kind'] == 'ParmVarDecl']
        if node.get('variadic'):
            params.append('...')
        lines.append(f'fun {name[4:]} = {name}({", ".join(params)}) : {ret}')

sections = {}
for line in lines:
    match = re.match(r'^(?:type|struct|enum|union|alias) (\w+)', line)
    if match and match[1] in groups:
        group = groups[match[1]]
        if group in sections:
            raise ValueError(f'Duplicate section: {group}')
        sections[group] = []
    sections[group].append(line)
if list(sections) != list(groups.values()):
    raise ValueError('CUI header sections changed; review group boundaries')

header = '# Generated by tools/generate.py from CUI 1.6.0. Do not edit.'
out = Path('src/cui/lib_cui')
out.mkdir(parents=True, exist_ok=True)
index = [header]
for group, body in sections.items():
    index.append(f'require "./lib_cui/{group}"')
    (out / f'{group}.cr').write_text('\n'.join([header, 'lib LibCUI', *body, 'end', '']))
out.with_suffix('.cr').write_text('\n'.join(index) + '\n')
subprocess.run(['crystal', 'tool', 'format', str(out)], check=True)
