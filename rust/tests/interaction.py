"""Run the installed UI on an isolated Qt surface with synthetic input."""
from pathlib import Path
import json, shutil, subprocess, tempfile, os
base=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as d:
    root=Path(d)
    for x in ['ui','assets']:shutil.copytree(base/x,root/x)
    shutil.copy2(base/'agent-mascot',root)
    (root/'mascot.json').write_text(json.dumps(dict(format='codex-mascot',version=1,mascot=dict(name='Test folder',coverImage='assets/MasCat/main.png',states={}))))
    subprocess.run(['ffmpeg','-v','error','-f','lavfi','-i','color=c=blue:s=144x144:r=25','-f','lavfi','-i','sine=frequency=440:sample_rate=48000','-t','1','-c:v','mpeg4','-c:a','aac',str(root/'clip.mp4')],check=True)
    p=root/'ui/Main.qml'
    s=p.read_text().replace("import QtQuick.Layouts","import QtQuick.Layouts\nimport QtTest as Test")
    s=s.replace('    function exercise() {','''
    Test.TestCase {id:t;when:false;name:"Input"}
    property string fixture:"FIXTURE"
    property bool verified:true
    Artwork{id:clip;file:fixture+"/clip.mp4";gain:1.6;rate:1.5;width:10;height:10;repeatMedia:true}
    Artwork{id:otherHalf;mirror:clip;file:clip.file;width:10;height:10;gain:0}
    function verify(ok,label){console.warn(ok?"PASS":"FAIL",label);if(!ok)verified=false}
    function exercise(){
        const c=studio.contentItem
        t.mouseDrag(c,270,201,0,430,Qt.LeftButton,Qt.NoModifier,4)
        verify(db.selected.length===2,"drag add")
        t.mouseDrag(c,120,630,0,-420,Qt.LeftButton,Qt.NoModifier,4)
        verify(db.selected.length===1,"drag remove")
        t.mousePress(c,270,201)
        t.mouseMove(c,270,630,4,Qt.LeftButton)
        verify(overShelf&&dragging,"highlight")
        t.keyClick(Qt.Key_Escape)
        t.mouseRelease(c,270,630)
        verify(db.selected.length===1&&!dragging,"cancel drag")
        t.mouseDrag(c,120,630,140,0,Qt.LeftButton,Qt.NoModifier,4)
        verify(db.selected.length===1,"keep inside")
        verify(clip.testedBuffers()>0,"video audio buffer")
        verify(otherHalf.videoSink?.videoSize.width===144,"shared video frame")
        clip.file=""
'''.replace('FIXTURE',d))
    s=s.replace('            editor.close();\n            projects =', '''            const target=t.findChild(editor.contentItem,"drop-running")
            const img=fixture+"/assets/MasCat/failed.png"
            verify(native.dropFixture(target,[img])&&editor.draft.states.running.image===img,"drop image")
            verify(native.dropFixture(target,[fixture+"/clip.mp4"])&&editor.draft.states.running.image.endsWith("clip.mp4"),"drop video")
            verify(native.dropFixture(target,[fixture+"/assets/MasCat/audio/meow_01.wav",fixture+"/assets/MasCat/audio/meow_02.wav"])&&editor.draft.states.running.sounds.length===2,"multiple sounds")
            editor.close()
            projects =''')
    s=s.replace('            placement.close();\n            key = "";','''            let meter=t.findChild(placement.contentItem,"scaleMeter")
            for(const axis of ["X","Y"]){
                const pos=t.findChild(placement.contentItem,"pos"+axis)
                const prop=axis==="X"?"customLeft":"customTop"
                const coord=axis==="X"?"cx":"cy"
                const start=placement.draft[prop]
                t.mousePress(pos,105,18)
                t.mouseMove(pos,85,18,5,Qt.LeftButton)
                const preview=pops[0][coord]
                verify(preview!==start&&placement.draft[prop]===start,"live "+axis)
                t.mouseRelease(pos,85,18)
                verify(placement.draft[prop]===preview,"release "+axis)
            }
            const startSize=pops[0].sizePx
            t.mousePress(meter,100,18)
            t.mouseMove(meter,160,18,5,Qt.LeftButton)
            verify(pops[0].sizePx>startSize&&placement.draft.scale===1,"live scale")
            t.keyClick(Qt.Key_Escape)
            t.mouseRelease(meter,160,18)
            verify(placement.visible&&pops[0].sizePx===startSize,"cancel scale")
            placement.close()
            key=""''')
    s=s.replace('            editor.close();\n            settings.edit();','''            const drop=t.findChild(editor.contentItem,"libraryDrop")
            verify(native.dropFixture(drop,[fixture])&&editor.imported?.name==="Test folder","folder")
            editor.imported=null
            verify(native.dropFixture(drop,[fixture+"/mascot.json"])&&editor.imported?.name==="Test folder","manifest")
            editor.close()
            settings.edit();''')
    s=s.replace("checkPassed = true;", """for(let i=0;i<100;i++){play("running",false);stop()}
            verify(pool.length<=8&&pops.length===0,"popup reuse")
            checkPassed = verified;""")
    p.write_text(s)
    r=subprocess.run(['./agent-mascot','--smoke'],cwd=d,env={**os.environ,'QT_FORCE_STDERR_LOGGING':'1','QT_QPA_PLATFORM':'offscreen','QT_QUICK_BACKEND':'software'},capture_output=True,text=True,timeout=16)
    print(r.stderr)
    assert r.returncode==0 and r.stderr.count('qml: PASS')==19 and 'FAIL' not in r.stderr and 'Error:' not in r.stderr
