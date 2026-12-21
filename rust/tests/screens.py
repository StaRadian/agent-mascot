"""Exercise real Qt screens using an isolated dashboard and test library."""
from pathlib import Path
import os, shutil, subprocess, tempfile

base = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for folder in ["ui", "assets"]:
        shutil.copytree(base / folder, root / folder)
    shutil.copy2(base / "agent-mascot", root)
    main = root / "ui/Main.qml"
    source = "import QtTest as Test\n" + main.read_text()
    main.write_text(source.replace("    function exercise() {", """
    Test.TestCase { id:mouse; when:false; name:"Screens" }
    property var ordered: Qt.application.screens.slice().sort((a,b)=>a.virtualX-b.virtualX)
    property var mainOutput: ordered[Math.floor(ordered.length/2)]
    property var rightOutput: ordered[ordered.length-1]
    property var leftOutput: ordered[0]
    property int midY: Math.round(mainOutput.virtualY+mainOutput.height/2)
    function check(v,reason) { if(!v) throw Error(reason); console.warn("PASS",reason) }
    function at(s,x) {
        placement.moved(x, midY-s.virtualY, s.name)
        placement.previewNow()
    }
    function exercise() {
        for (let s of ordered) console.warn("screen",s.name,s.virtualX,s.virtualY,s.width,s.height)
        currentId=db.selected[0].id
        placement.edit()
        at(leftOutput,0)
    }
    function exerciseMore(step) {
        const w=pops[0]
        console.warn("step",step,w.cx,w.cy,w.width,w.offsetX,w.display.name,w.extras.length)
        if (step===1) {
            check(w.width===88 && w.offsetX===-88 && !w.extras.length,"outside half clipped")
            at(mainOutput,mainOutput.width-60)
        } else if (step===2) {
            const h=mouse.findChild(w.contentItem,"mascotHandle")
            if (mainOutput===rightOutput) at(mainOutput,mainOutput.width)
            else {
                mouse.wait(30)
                mouse.mouseDrag(h,80,80,60,0,Qt.LeftButton,Qt.NoModifier,10)
            }
        } else if (step===3) {
            if (mainOutput!==rightOutput) {
                check(w.extras.length===1 && w.width===88 && w.extras[0].width===88 &&
                      w.offsetX===-88 && w.extras[0].offsetX===0,"split at right seam")
                const h=mouse.findChild(w.extras[0].contentItem,"fragmentHandle")
                mouse.mouseDrag(h,10,80,60,0,Qt.LeftButton,Qt.NoModifier,4)
            } else check(w.width===88,"right edge")
            placement.commit()
            placement.edit()
        } else if (step===4) {
            check(w.display.name===rightOutput.name && (w.extras.length===(mainOutput===rightOutput?0:1)) &&
                (mainOutput===rightOutput || w.cx===60),"side monitor saved and reopened")
            if (mainOutput!==leftOutput) {
                const h=mouse.findChild(w.contentItem,"mascotHandle")
                mouse.mouseDrag(h,70,80,leftOutput.virtualX+300-rightOutput.virtualX-w.cx,0,Qt.LeftButton,Qt.NoModifier,4)
                if(w.display.name!==leftOutput.name || w.cx!==300 || w.extras.length) throw Error("long drag to left output")
                const p=placement.coordinate(0,leftOutput.virtualX+leftOutput.width-30)
                placement.moved(p.customLeft,p.customTop,p.monitorDevice)
                placement.previewNow()
            } else at(leftOutput,100)
        } else if (step===5) {
            check(w.display.name===leftOutput.name && (mainOutput===leftOutput ||
                (w.width===118 && w.extras[0].width===58)),"left coordinate")
            placement.selectOutput(Qt.application.screens.findIndex(s=>s.name===mainOutput.name))
        } else {
            check(w.display.name===mainOutput.name && w.cx<=mainOutput.width,"monitor picker")
            checkPassed=true
        }
    }
    function originalExercise() {""").replace("function exerciseMore(step) {\n        if (step === 1)", "function originalMore(step) {\n        if (step === 1)"))
    env = dict(os.environ, QT_FORCE_STDERR_LOGGING="1")
    env.setdefault("QT_QPA_PLATFORM","offscreen")
    if env["QT_QPA_PLATFORM"]=="offscreen":
        env["QT_QUICK_BACKEND"]="software"
    run = subprocess.run(["./agent-mascot","--smoke"],cwd=root,env=env,timeout=15,stderr=subprocess.PIPE,text=True)
    import sys
    sys.stderr.write(run.stderr)
    run.check_returncode()
    assert run.stderr.count("qml: PASS")==5 and "Error:" not in run.stderr
