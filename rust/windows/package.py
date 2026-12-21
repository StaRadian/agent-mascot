"""Bundle MSYS2 UCRT64 Qt and dependencies into a fresh directory."""
from pathlib import Path
import os, re, shutil, subprocess, sys

root = Path(__file__).resolve().parents[1]
qt = Path(os.environ['QT_WIN'])
lib = qt / 'share/qt6'
exe, out = map(Path, sys.argv[1:])
out.mkdir(parents=True, exist_ok=False)
shutil.copy2(exe, out / 'AgentMascot.exe')
for folder in ['ui', 'assets']:
    shutil.copytree(root / folder, out / folder, ignore=shutil.ignore_patterns('*.cpp', 'Tasks.qml'))
for name in ['LICENSE', 'THIRD-PARTY-NOTICES.txt']:
    shutil.copy2(root / name, out)
shutil.copy2(root / 'windows/README.md',out)
shutil.copytree(qt / 'share/licenses', out / 'licenses')
shutil.copy2(next((qt/'share/icu').glob('*/LICENSE')),out/'licenses/ICU-LICENSE')
(out / 'qt.conf').write_text('[Paths]\nPrefix=.\nPlugins=plugins\nQmlImports=qml\n')
for module in ['QML','QtQml','QtQuick','QtCore','QtMultimedia','Qt/labs']:
    shutil.copytree(lib / 'qml' / module, out / 'qml' / module,
                    ignore=shutil.ignore_patterns('*.qmltypes','tooling','DesignHelpers','Particles','LocalStorage','VectorImage','Imagine','Universal','Fusion','Material','FluentWinUI3','Native','NativeStyle','Windows','Settings','FolderListModel'))
for plugin in ['platforms/qwindows','imageformats/qgif','imageformats/qico','imageformats/qjpeg','imageformats/qsvg','imageformats/qwebp','multimedia/windowsmediaplugin']:
    name = Path('plugins',plugin+'.dll')
    (out / name).parent.mkdir(parents=True,exist_ok=True)
    shutil.copy2(lib / name, out / name)
available = {p.name.lower():p for p in (qt / 'bin').glob('*.dll')}
todo = [out/'AgentMascot.exe',*out.rglob('*.dll')]
external = set()
while todo:
    info = subprocess.check_output([os.environ.get('OBJDUMP','objdump'),'-p',todo.pop()],text=True,errors='replace')
    for name in re.findall(r'DLL Name: (\S+)',info):
        src = available.get(name.lower())
        if src is None:
            if not name.lower().startswith('api-ms-'):
                external.add(name.lower())
        elif not (out/src.name).exists():
            todo.append(Path(shutil.copy2(src,out)))
print('System dependencies:', *sorted(external))
