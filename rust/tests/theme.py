"""Exercise theme preview, rollback, persistence and registration on a disposable UI."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

base = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for folder in ["ui", "assets"]:
        shutil.copytree(base / folder, root / folder)
    shutil.copy2(base / "agent-mascot", root)
    main = root / "ui/Main.qml"
    source = "import QtTest as Test\n" + main.read_text()
    source = source.replace("    function exercise() {", """
    Test.TestCase { id:uiTest; when:false; name:"Theme" }
    function exercise() {
        const initial = colors.dark
        if (initial !== systemDark || themeMode !== "system") throw Error("system")
        settings.edit()
        const pick = uiTest.findChild(settings.contentItem,"themePicker")
        pick.activated(initial ? 1 : 2)
        if(colors.dark === initial) throw Error("preview")
        settings.close()
        if(colors.dark !== initial) throw Error("cancel")
        settings.edit()
        pick.activated(1)
        if(colors.dark || studio.color.toString()!=="#f4f0e5") throw Error("light")
        pick.activated(2)
        if(!colors.dark || studio.color.toString()!=="#1c1c1c") throw Error("dark")
        settings.set("english",true)
        settings.commit()
        if(!colors.dark || call("load").settings.theme!=="dark") throw Error("save")
        const b=uiTest.findChild(studio.contentItem,"registerMascot")
        if (b.text!=="Add mascot" || b.symbol!=="Add") throw Error("registration icon")
        uiTest.mouseClick(b)
        if(!editor.visible) throw Error("registration click")
        editor.close()
        settings.edit()
        if(pick.currentIndex!==2) throw Error("reopen")
        console.warn("PASS system preview cancel light dark save register reopen")
    }
    function originalExercise() {""")
    main.write_text(source)
    env = dict(os.environ, QT_FORCE_STDERR_LOGGING="1")
    env.setdefault("QT_QPA_PLATFORM","offscreen")
    if env["QT_QPA_PLATFORM"]=="offscreen":
        env["QT_QUICK_BACKEND"]="software"
    run = subprocess.run(["./agent-mascot","--smoke"],cwd=root,env=env,timeout=15,stderr=subprocess.PIPE,text=True)
    print(run.stderr)
    run.check_returncode()
    assert "PASS system" in run.stderr and "Error:" not in run.stderr
    assert json.loads((root/".smoke/library.json").read_text())["settings"]["theme"]=="dark"
