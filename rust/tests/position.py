"""Check the mascot window itself with synthetic Qt mouse events."""
import os, shutil, subprocess, tempfile
from pathlib import Path

base = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for folder in ["ui", "assets"]:
        shutil.copytree(base / folder, root / folder)
    shutil.copy2(base / "agent-mascot", root)
    main = root / "ui/Main.qml"
    source = "import QtTest as Test\n" + main.read_text()
    source = source.replace("    function exercise() {", """
    Test.TestCase { id:mouse; when:false; name:"WindowDrag" }
    function dragCheck() {
        const w = pops[0], h = mouse.findChild(w.contentItem,"mascotHandle")
        const x = w.cx, y = w.cy
        mouse.mousePress(h,88,88)
        mouse.mouseMove(h,48,58,5,Qt.LeftButton)
        if(!h.ghost || placement.draft.customLeft!==x-40)
            throw Error("preview drag")
        mouse.keyClick(Qt.Key_Escape)
        mouse.mouseRelease(h,48,58)
        if(!placement.visible || placement.draft.customLeft!==x || h.ghost)
            throw Error("preview cancel")
        mouse.mouseDrag(h,88,88,-60,-40,Qt.LeftButton,Qt.NoModifier,4)
        if(w.cx!==x-60 || w.cy!==y-40)
            throw Error("preview drop "+w.cx+" "+w.cy+" from "+x+" "+y)
        placement.commit()
        placement.edit()
        if(pops[0].cx!==x-60 || pops[0].cy!==y-40)
            throw Error("reopen")
        console.warn("PASS placement drag cancel save reopen")
    }
    function exercise() {""")
    source = source.replace("            placement.close();\n            key =","            dragCheck(); placement.close();\n            key =")
    source = source.replace('            project.edit();','''            play("running",false)
            mouse.wait(70)
            const w = pops[0], h = mouse.findChild(w.contentItem,"mascotHandle")
            const x = w.cx, y = w.cy
            mouse.mouseDrag(h,88,88,-55,-43,Qt.LeftButton,Qt.NoModifier,4)
            if(pops.length!==2 || w.cx!==x-55 || w.cy!==y-43)
                throw Error("direct drag "+pops.length+" "+w.cx+" "+w.cy+" "+pops[1]?.cx+" "+x+" "+y)
            const saved = call("load").selected
            if(saved[0].customLeft!==x-55 || saved[0].states.running.playback.customTop!==y-43 || saved[1].customLeft===x-55)
                throw Error("wrong saved copy")
            play("running",false)
            if(pops[0].cx!==x-55 || pops[0].cy!==y-43)
                throw Error("replay")
            console.warn("PASS direct drag save replay")
            stop()
            project.edit();''')
    main.write_text(source)
    env = dict(os.environ, QT_FORCE_STDERR_LOGGING="1")
    env.setdefault("QT_QPA_PLATFORM","offscreen")
    if env["QT_QPA_PLATFORM"]=="offscreen":
        env["QT_QUICK_BACKEND"]="software"
    run = subprocess.run(["./agent-mascot","--smoke"],cwd=root,env=env,timeout=15,stderr=subprocess.PIPE,text=True)
    import sys
    sys.stderr.write(run.stderr)
    assert "PASS direct drag save replay" in run.stderr and "PASS placement drag cancel save reopen" in run.stderr
    run.check_returncode()
