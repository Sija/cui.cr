"""Compare Crystal and C type layouts, then link every declared function (Unix)."""
from pathlib import Path
import re
import subprocess
import tempfile
import sys

index = Path('src/cui/lib_cui.cr')
groups = re.findall(r'^require "\./lib_cui/(\w+)"$', index.read_text(), re.M)
directory = index.with_suffix('')
if not groups or sorted(groups) != sorted(p.stem for p in directory.glob('*.cr')):
    raise SystemExit('Binding index does not match the generated files')
source = '\n'.join((directory / f'{group}.cr').read_text() for group in groups)
c = ['#include <cui/cui_app.h>', '#include <cui/cui_render.h>', '#include <stdio.h>',
     '#include <stddef.h>', 'int main(void) {']
cr = ['require "../../src/cui"']
functions = re.findall(r'fun \w+ = (cui_\w+)\b', source)
for fn in functions:
    c.append(f'printf("%p\\n", (void *)&{fn});')
for kind, name, body in re.findall(r'^  (struct|union|enum) (\w+)\n(.*?)^  end', source, re.M | re.S):
    native = 'cui_' + re.sub(r'(?<!^)([A-Z])', r'_\1', name).lower()
    c.append(f'printf("{name} %zu\\n", sizeof({native}));')
    cr.append(f'puts "{name} #{{sizeof(LibCUI::{name})}}"')
    for key in re.findall(r'^    (\w+) : ', body, re.M):
        field = key[:-1] if key in ['__', 'end_', 'out_', 'in_', 'type_', 'fun_', 'class_', 'def_', 'alias_', 'select_', 'next_', 'begin_'] else key
        c.append(f'printf("{name}.{key} %zu\\n", offsetof({native}, {field}));')
        cr.append(f'puts "{name}.{key} #{{offsetof(LibCUI::{name}, @{key})}}"')
c.append('}')
with tempfile.TemporaryDirectory(dir='lib') as tmp:
    exe = tmp + '/check'
    flags = ['-framework', 'Cocoa', '-framework', 'QuartzCore', '-framework', 'OpenGL'] if sys.platform == 'darwin' else ['-lX11', '-ldl', '-lm', '-lpthread']
    subprocess.run(['cc', '-Ilib/cui-native/include', '-x', 'c', '-', '-x', 'none',
                    'lib/native-build/libcui.a', *flags, '-o', exe], input='\n'.join(c).encode(), check=True)
    expected = subprocess.check_output([exe]).splitlines()[len(functions):]
    probe = Path(tmp) / 'check.cr'
    probe.write_text('\n'.join(cr))
    actual = subprocess.check_output(['crystal', 'run', str(probe)]).splitlines()
    if expected != actual:
        raise SystemExit(str([(a, b) for a, b in zip(expected, actual) if a != b][:10]))
    print(f'{len(functions)} symbols linked, {len(actual)} sizes and offsets matched')
