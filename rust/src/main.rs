#![cfg_attr(all(windows, not(test)), windows_subsystem = "windows")]
#[cfg(windows)]
mod win_events;
use std::sync::Arc;
mod archive;
mod audio;
mod hooks;
mod storage;
mod watch;
use serde_json::{Value as V, json};
use std::{
    cell::RefCell,
    env,
    ffi::{CStr, CString, c_char},
    fs, io,
    path::{Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const STATES: [&str; 6] = [
    "idle",
    "running",
    "needsAttention",
    "completed",
    "failed",
    "interrupted",
];
fn id() -> String {
    format!(
        "{:x}",
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    )
}
fn home(key: &str, default: &str) -> PathBuf {
    env::var_os(key).map(PathBuf::from).unwrap_or_else(|| {
        PathBuf::from(
            env::var_os(if cfg!(windows) { "USERPROFILE" } else { "HOME" }).expect("user home"),
        )
        .join(default)
    })
}
fn atomic(path: &Path, data: &[u8]) -> io::Result<()> {
    fs::create_dir_all(path.parent().unwrap())?;
    let temp = path.with_extension(id());
    use std::io::Write;
    let mut options = fs::OpenOptions::new();
    #[cfg(unix)]
    std::os::unix::fs::OpenOptionsExt::mode(&mut options, 0o600);
    let mut file = options.create_new(true).write(true).open(&temp)?;
    let result = (|| {
        file.write_all(data)?;
        if path.exists() {
            file.set_permissions(fs::metadata(path)?.permissions())?
        }
        file.sync_all()?;
        drop(file);
        fs::rename(&temp, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(temp);
    }
    result
}
fn mascot(root: &Path, cat: bool) -> V {
    let name = if cat { "MasCat" } else { "Base mascot" };
    let folder = root.join(if cat {
        "assets/MasCat"
    } else {
        "assets/images"
    });
    let mut m = json!({"id":if cat{"mascat"}else{"base"},"name":name,"coverImage":folder.join("main.png"),"events":&STATES[1..],"volume":1,"speed":1,"scale":1,"position":"bottom-right","hideBehindTaskbar":true,"loop":false});
    for key in STATES {
        let alert = matches!(key, "needsAttention" | "completed" | "failed");
        let file = if key == "needsAttention" {
            "attention"
        } else {
            key
        };
        let sounds = if !alert {
            vec![]
        } else if cat {
            (1..=7)
                .map(|n| folder.join(format!("audio/meow_{n:02}.wav")))
                .collect()
        } else {
            vec![root.join(format!("assets/sounds/{file}.wav"))]
        };
        m["states"][key] = json!({"image":folder.join(format!("{file}.png")),"sounds":sounds,"soundEnabled":true,"playback":{"imageDurationMs":2000,"holdUntilClick":alert},"spriteRows":1,"spriteColumns":1,"frameDurationMs":100});
    }
    m
}
fn defaults(root: &Path) -> V {
    let cat = mascot(root, true);
    let mut selected = cat.clone();
    selected["sourceId"] = json!("mascat");
    selected["id"] = json!(id());
    let english = env::var("LANG").is_ok_and(|v| v.starts_with("en"));
    json!({"installed":[mascot(root,false),cat],"selected":[selected],"sort":0,"settings":{
        "english":english,"autoWatch":true,"included":{},"excluded":{},"recent":100,"autoStart":false,"alwaysTop":true,"idle":false,"activate":true,
        "codex":home("CODEX_HOME",".codex"),"claude":home("CLAUDE_CONFIG_DIR",".claude")}})
}
fn hash_file(path: &Path) -> Result<String> {
    unsafe extern "C" {
        fn fileDigest(path: *const c_char, bytes: *mut u8) -> bool;
    }
    let name = CString::new(path.as_os_str().as_encoded_bytes())?;
    let mut output = [0u8; 32];
    // The Qt helper writes exactly 32 bytes to the caller-owned array.
    if !unsafe { fileDigest(name.as_ptr(), output.as_mut_ptr()) } {
        return Err("Could not read media".into());
    }
    use std::fmt::Write;
    let mut result = String::with_capacity(64);
    for b in output {
        write!(&mut result, "{b:02x}")?
    }
    Ok(result)
}
fn media(source: &Path, dest: Option<&Path>, base: Option<&Path>) -> Result<PathBuf> {
    let src = if let Some(dir) = base {
        let mut cur = dir.to_owned();
        for part in source.components() {
            let std::path::Component::Normal(part) = part else {
                return Err("Invalid package path".into());
            };
            cur.push(part);
            if cur.is_symlink() {
                return Err("Symbolic link in package".into());
            }
        }
        let p = cur.canonicalize()?;
        if !p.starts_with(dir) {
            return Err("Media outside package".into());
        }
        p
    } else {
        source.canonicalize()?
    };
    if !src.is_file() {
        return Err("Missing media".into());
    }
    let ext = src
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_lowercase();
    if !matches!(
        ext.as_str(),
        "png"
            | "jpg"
            | "jpeg"
            | "gif"
            | "webp"
            | "mp4"
            | "mkv"
            | "webm"
            | "mov"
            | "wav"
            | "mp3"
            | "ogg"
            | "flac"
            | "m4a"
    ) {
        return Err("Unsupported media".into());
    }
    let Some(dest) = dest else { return Ok(src) };
    let digest = hash_file(&src)?;
    let file = dest.join(format!("{digest}.{ext}"));
    if dest.is_symlink() || file.is_symlink() {
        return Err("Unexpected media link".into());
    }
    fs::create_dir_all(dest)?;
    if !file.exists() || hash_file(&file)? != digest {
        let tmp = dest.join(format!(".{}.tmp", id()));
        let copy = (|| -> Result<()> {
            fs::copy(&src, &tmp)?;
            if hash_file(&tmp)? != digest {
                return Err("Media changed during import".into());
            }
            fs::rename(&tmp, &file)?;
            Ok(())
        })();
        if let Err(err) = copy {
            let _ = fs::remove_file(tmp);
            return Err(err);
        }
    }
    Ok(file)
}
fn preview(file: &Path) -> Result<V> {
    let file = if file.is_dir() {
        file.join("mascot.json")
    } else {
        file.to_owned()
    };
    if file.is_symlink() {
        return Err("Invalid manifest link".into());
    }
    let mut bundle: V = serde_json::from_slice(&fs::read(&file)?)?;
    if bundle["format"] != "codex-mascot" || bundle["version"] != 1 {
        return Err("Expected codex-mascot v1".into());
    }
    let mut m = bundle["mascot"].take();
    if !m["name"].is_string() || !m["states"].is_object() {
        return Err("Incomplete mascot".into());
    }
    let dir = file.parent().unwrap().canonicalize()?;
    let uid = id();

    m["id"] = json!(uid);
    m.as_object_mut().unwrap().remove("sourceId");
    if m["events"].is_array() {
        m["idleExplicit"] = json!(true)
    }
    for key in STATES {
        let playback = &m["states"][key]["playback"];
        for src in [&m, playback] {
            for (field, min, max) in [
                ("volume", 0., 2.),
                ("scale", 0.1, 4.),
                ("speed", 0.25, 3.),
                ("imageDurationMs", 0., 600000.),
            ] {
                if !src[field].is_null()
                    && !src[field]
                        .as_f64()
                        .is_some_and(|n| (min..=max).contains(&n))
                {
                    return Err(format!("Invalid {field}").into());
                }
            }
        }
    }
    map_media(&mut m, None, Some(&dir))?;
    Ok(m)
}
fn map_media(m: &mut V, dest: Option<&Path>, base: Option<&Path>) -> Result<()> {
    let mut cache = std::collections::HashMap::<String, PathBuf>::new();
    let mut copy = |v: &mut V| -> Result<()> {
        if !v.is_null() && !v.is_string() {
            return Err("Expected local media path".into());
        }
        if let Some(path) = v.as_str().filter(|s| !s.is_empty()) {
            let path = path.replace('\\', "/");
            if !cache.contains_key(&path) {
                cache.insert(path.clone(), media(Path::new(&path), dest, base)?);
            }
            *v = json!(cache[&path]);
        }
        Ok(())
    };
    copy(&mut m["coverImage"])?;
    for key in STATES {
        let s = &mut m["states"][key];
        if s.is_null() {
            *s = json!({})
        }
        if !s.is_object()
            || !(s["playback"].is_null() || s["playback"].is_object())
            || !(s["sounds"].is_null() || s["sounds"].is_array())
        {
            return Err("Invalid state".into());
        }
        copy(&mut s["image"])?;
        copy(&mut s["sound"])?;
        if let Some(list) = s["sounds"].as_array_mut() {
            for path in list {
                copy(path)?
            }
        }
    }
    if !m["events"].is_array() {
        m["events"] = json!(&STATES[1..])
    }
    Ok(())
}
fn install(mut m: V, library: &Path) -> Result<V> {
    let uid = if let Some(uid) = m["id"].as_str() {
        uid.to_owned()
    } else {
        id()
    };
    if uid.is_empty()
        || uid.len() > 96
        || !uid
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err("Invalid mascot ID".into());
    }
    let dest = library.join(format!("mascot-{uid}"));
    if dest.is_symlink() {
        return Err("Unexpected library link".into());
    }
    let existing = dest.exists();
    fs::create_dir_all(library)?;
    if !existing {
        fs::create_dir(&dest)?;
    }
    let result = (|| -> Result<()> {
        let media_dir = dest.join("media");
        map_media(&mut m, Some(&media_dir), None)?;
        let mut portable = m.clone();
        fn relative(v: &mut V, dir: &Path) {
            match v {
                V::Object(o) => {
                    for c in o.values_mut() {
                        relative(c, dir)
                    }
                }
                V::Array(a) => {
                    for c in a {
                        relative(c, dir)
                    }
                }
                V::String(s) => {
                    if let Ok(r) = Path::new(s).strip_prefix(dir) {
                        *s = r
                            .components()
                            .map(|part| part.as_os_str().to_string_lossy())
                            .collect::<Vec<_>>()
                            .join("/")
                    }
                }
                _ => {}
            }
        }
        relative(&mut portable, &dest);
        atomic(
            &dest.join("mascot.json"),
            &serde_json::to_vec_pretty(
                &json!({"format":"codex-mascot","version":1,"mascot":portable}),
            )?,
        )?;
        Ok(())
    })();
    if let Err(e) = result {
        if !existing {
            let _ = fs::remove_dir_all(dest);
        }
        return Err(e);
    }
    Ok(m)
}
// Map portable Windows library paths onto the copied Linux data tree.
fn relocate(value: &mut V, base: &Path) {
    let Some(s) = value.as_str() else { return };
    if s.is_empty() || Path::new(s).is_file() {
        return;
    }
    let path = s.replace('\\', "/");
    let rel = path
        .rsplit_once("/library/")
        .map(|(_, tail)| format!("library/{tail}"))
        .unwrap_or(path);
    if Path::new(&rel)
        .components()
        .all(|p| matches!(p, std::path::Component::Normal(_)))
        && base.join(&rel).is_file()
    {
        *value = json!(base.join(rel));
    }
}
fn migrate(mut data: V, root: &Path, dir: &Path) -> Result<V> {
    if !data.is_object() {
        return Err("Invalid library".into());
    }
    let defaults = defaults(root);
    if !data["sort"].is_number() {
        data["sort"] = json!(match data["installedSort"].as_str() {
            Some("name") => 1,
            Some("preference") => 3,
            _ => 0,
        })
    }
    if let Some(r) = data["installedPanelRatio"].as_f64()
        && data["ratio"].is_null()
    {
        data["ratio"] = json!(r.clamp(0.2, 0.8))
    }

    if data["settings"].is_null() {
        data["settings"] = defaults["settings"].clone()
    }
    if data["selected"].is_null() {
        data["selected"] = json!([])
    }
    for group in ["installed", "selected"] {
        for m in data[group].as_array_mut().ok_or("Invalid library")? {
            if !m.is_object() || !(m["states"].is_object() || m["states"].is_null()) {
                return Err("Invalid legacy entry".into());
            }
            if m["id"].is_null() {
                m["id"] = json!(id())
            }
            if let Some(p) = m.get_mut("coverImage") {
                relocate(p, dir)
            }
            if let Some(p) = m.get_mut("media") {
                relocate(p, dir)
            }
            if let Some(file) = m["media"].as_str().map(str::to_owned) {
                let file = dir.join(file.replace('\\', "/"));
                for k in STATES {
                    if m["states"][k]["image"].is_null() {
                        m["states"][k]["image"] = json!(file)
                    }
                }
                if m["coverImage"].is_null() {
                    m["coverImage"] = json!(file)
                }
                m.as_object_mut().unwrap().remove("media");
            }
            if !m["events"].is_array() {
                m["events"] = json!(&STATES[1..])
            }
            for k in STATES {
                if m["states"][k].is_null() {
                    m["states"][k] = json!({})
                }
                let state = &mut m["states"][k];
                if !state.is_object() {
                    return Err("Invalid state in library".into());
                }
                for key in ["image", "sound"] {
                    if let Some(path) = state.get_mut(key) {
                        relocate(path, dir)
                    }
                }
                if let Some(sounds) = state["sounds"].as_array_mut() {
                    for path in sounds {
                        relocate(path, dir)
                    }
                }
            }
        }
    }
    if let Some(ids) = data["selectedIds"].take().as_array()
        && data["selected"].as_array().unwrap().is_empty()
    {
        for sid in ids {
            if let Some(mut m) = data["installed"]
                .as_array()
                .unwrap()
                .iter()
                .find(|v| v["id"] == *sid)
                .cloned()
            {
                m["sourceId"] = sid.clone();
                m["id"] = json!(id());
                data["selected"].as_array_mut().unwrap().push(m)
            }
        }
    }
    data.as_object_mut().unwrap().remove("selectedIds");
    Ok(data)
}
struct App {
    audio: audio::Boost,
    data: Arc<V>,
    dir: PathBuf,
    writer: storage::Writer,
    history: Vec<Arc<V>>,
    redo: Vec<Arc<V>>,
    preview_rx: Option<std::sync::mpsc::Receiver<V>>,
    worker: Option<watch::Worker>,
    out: CString,
}
impl App {
    fn save(&mut self, next: V) -> Result<()> {
        let next = Arc::new(next);
        self.writer.write(&next)?;
        let requires_flush = self.data["settings"] != next["settings"]
            || self.data["installed"].as_array().map(Vec::len)
                != next["installed"].as_array().map(Vec::len);
        if requires_flush && let Err(e) = self.writer.flush() {
            self.writer.write(&self.data)?;
            return Err(e);
        }
        let startup = (|| -> Result<()> {
            if self.data["settings"]["autoStart"] != next["settings"]["autoStart"] {
                #[cfg(windows)]
                {
                    unsafe extern "C" {
                        fn windowsStartup(enabled: bool) -> bool;
                    }
                    if !unsafe { windowsStartup(next["settings"]["autoStart"] == true) } {
                        return Err("Could not update Windows startup settings".into());
                    }
                }
                #[cfg(unix)]
                {
                    let path =
                        home("XDG_CONFIG_HOME", ".config").join("autostart/agent-mascot.desktop");
                    if next["settings"]["autoStart"] == true {
                        let exe = env::current_exe()?;
                        atomic(&path,format!("[Desktop Entry]\nType=Application\nName=Agent Mascot\nExec=\"{}\" --tray\n",exe.display()).as_bytes())?;
                    } else if path.exists() {
                        fs::remove_file(path)?
                    }
                }
            }

            Ok(())
        })();
        if let Err(e) = startup {
            self.writer.write(&self.data)?;
            self.writer.flush()?;
            return Err(e);
        }

        if self.data["settings"] != next["settings"]
            && let Some(w) = &self.worker
        {
            let _ = w.tx.send(next["settings"].clone());
        }
        if self.worker.is_some() && self.data["selected"] != next["selected"] {
            self.audio.warm(&next)
        }
        self.data = next;
        Ok(())
    }
    fn call(&mut self, op: &str, data: V) -> Result<V> {
        match op {
            "load" => return Ok((*self.data).clone()),
            "id" => return Ok(json!(id())),
            "patch" => {
                let mut next = (*self.data).clone();
                let group = if data["sourceId"].is_string() {
                    "selected"
                } else {
                    "installed"
                };
                let current = next[group]
                    .as_array_mut()
                    .unwrap()
                    .iter_mut()
                    .find(|m| m["id"] == data["id"])
                    .ok_or("Missing item")?;
                *current = data;
                return self.call("save", next);
            }
            "save" => {
                if data != *self.data {
                    let prev = self.data.clone();
                    self.save(data)?;
                    if ["installed", "selected", "sort", "ratio"]
                        .iter()
                        .any(|k| prev[*k] != self.data[*k])
                    {
                        self.redo.clear();
                        self.history.push(prev);
                    }
                    if self.history.len() > 100 {
                        self.history.remove(0);
                    }
                }
            }
            "usage" => {
                for m in Arc::make_mut(&mut self.data)["installed"]
                    .as_array_mut()
                    .ok_or("Invalid library")?
                {
                    if let Some(v) = data
                        .as_array()
                        .and_then(|list| list.iter().find(|v| v["id"] == m["id"]))
                    {
                        m["usage"] = v["usage"].clone()
                    }
                }
                self.writer.write(&self.data)?;
            }
            "undo" | "redo" => {
                let undo = op == "undo";
                if let Some(previous) = if undo {
                    self.history.last()
                } else {
                    self.redo.last()
                }
                .cloned()
                {
                    let mut prev = (*previous).clone();
                    prev["settings"] = self.data["settings"].clone();
                    for m in prev["installed"].as_array_mut().unwrap() {
                        if let Some(now) = self.data["installed"]
                            .as_array()
                            .unwrap()
                            .iter()
                            .find(|n| n["id"] == m["id"])
                        {
                            m["usage"] = now["usage"].clone()
                        }
                    }
                    let old = self.data.clone();
                    self.save(prev)?;
                    if undo {
                        self.history.pop();
                        self.redo.push(old)
                    } else {
                        self.redo.pop();
                        self.history.push(old)
                    }
                }
                return Ok((*self.data).clone());
            }
            "hooks" => {
                if self.worker.is_none() {
                    return Err("Disabled in smoke test".into());
                }
                let agent = data["agent"].as_str().ok_or("agent")?;
                let dir = self.data["settings"][agent].as_str().ok_or("directory")?;
                hooks::configure(agent, Path::new(dir), data["enable"] == true)?;
                return Ok(json!(true));
            }
            "boost" if self.worker.is_some() => return Ok(json!(self.audio.start(&data))),
            "silence" => self.audio.stop(data.as_str().unwrap_or_default()),
            "recent" if self.worker.is_some() => {
                let mut cfg = self.data["settings"].clone();
                cfg["recent"] = data;
                self.preview_rx = Some(watch::project_preview(cfg));
            }
            "recentResult" => {
                if let Some(v) = self.preview_rx.as_ref().and_then(|r| r.try_recv().ok()) {
                    return Ok(v);
                }
            }
            "poll" => {
                if let Some(e) = self.writer.error() {
                    return Err(format!("Save failed: {e}").into());
                }
                if let Some(error) = self.audio.error() {
                    return Ok(json!({"error":error}));
                }
                if let Some(w) = &self.worker
                    && let Ok(v) = w.rx.try_recv()
                {
                    return Ok(v);
                }
            }
            "import" => return preview(Path::new(data.as_str().ok_or("Missing path")?)),
            "archive" => {
                self.writer.flush()?;
                return Ok(json!(archive::unused(
                    &self.dir,
                    std::iter::once(&self.data)
                        .chain(&self.history)
                        .chain(&self.redo)
                        .map(Arc::as_ref)
                )?));
            }
            "install" => return install(data, &self.dir.join("library")),
            _ => {}
        }
        Ok(V::Null)
    }
}
thread_local!(static APP:RefCell<Option<App>>=const{RefCell::new(None)});
#[unsafe(no_mangle)]
unsafe extern "C" fn dispatch(op: *const c_char, data: *const c_char) -> *const c_char {
    // Synchronous calls on Qt's GUI thread. The response is copied before the next call.
    let op = unsafe { CStr::from_ptr(op) }.to_string_lossy();
    let bytes = unsafe { CStr::from_ptr(data) }.to_bytes();
    APP.with_borrow_mut(|app| {
        let app = app.as_mut().unwrap();
        let result = serde_json::from_slice(bytes)
            .map_err(Into::into)
            .and_then(|v| app.call(&op, v))
            .unwrap_or_else(|e| json!({"error":e.to_string()}));
        app.out = CString::new(result.to_string()).unwrap();
        app.out.as_ptr()
    })
}
unsafe extern "C" {
    fn desktop(root: *const c_char, hidden: bool, smoke: bool) -> i32;
}
fn main() -> Result<()> {
    if env::args().nth(1).as_deref() == Some("--hook") {
        let _ = hooks::forward(&env::args().nth(2).unwrap_or_default());
        return Ok(());
    }
    let smoke = env::args().any(|v| v == "--smoke");
    let exe = env::current_exe()?;
    let root = exe.parent().ok_or("Missing executable directory")?;
    let root = if root.join("ui/Main.qml").is_file() {
        root.to_owned()
    } else {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
    };
    let dir = if smoke {
        env::current_dir()?.join(".smoke")
    } else {
        #[cfg(windows)]
        {
            home("LOCALAPPDATA", "AppData/Local").join("AgentMascot-Rust")
        }
        #[cfg(unix)]
        home("XDG_DATA_HOME", ".local/share").join("agent-mascot")
    };
    let path = dir.join("library.json");
    let legacy = dir.join("config/library.json");
    if !smoke && !path.exists() && legacy.is_file() {
        let original: V = serde_json::from_slice(&fs::read(&legacy)?)?;
        let converted = migrate(original, &root, &dir)?;
        atomic(&path, &serde_json::to_vec_pretty(&converted)?)?;
    }
    let data = if path.exists() && !smoke {
        storage::load(&path)?
    } else {
        defaults(&root)
    };
    let migrated = migrate(data.clone(), &root, &dir)?;
    if data != migrated && !smoke && path.exists() {
        fs::copy(&path, dir.join(format!("library-{}.bak", id())))?;
        atomic(&path, &serde_json::to_vec_pretty(&migrated)?)?;
    }
    let data = migrated;
    if !data["installed"].is_array()
        || !data["selected"].is_array()
        || !data["settings"].is_object()
    {
        return Err("Invalid library.json".into());
    }
    let worker = (!smoke).then(|| watch::start(data["settings"].clone()));
    let mut audio = audio::Boost::default();
    if !smoke {
        audio.warm(&data)
    }
    APP.set(Some(App {
        writer: storage::Writer::new(dir.clone()),
        data: Arc::new(data),
        dir,
        audio,
        history: vec![],
        redo: vec![],
        preview_rx: None,
        worker,
        out: CString::default(),
    }));
    let base = CString::new(root.as_os_str().as_encoded_bytes())?;
    let status = unsafe { desktop(base.as_ptr(), env::args().any(|v| v == "--tray"), smoke) };
    APP.with_borrow(|app| app.as_ref().unwrap().writer.flush())?;
    if status != 0 {
        return Err(format!("Qt exited with {status}").into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn original_assets() {
        let root = Path::new(".");
        let d = defaults(root);
        for m in d["installed"].as_array().unwrap() {
            for key in STATES {
                let s = &m["states"][key];
                assert!(Path::new(s["image"].as_str().unwrap()).is_file());
                for p in s["sounds"].as_array().unwrap() {
                    assert!(Path::new(p.as_str().unwrap()).is_file())
                }
            }
        }
        assert_eq!(
            d["selected"][0]["states"]["failed"]["sounds"]
                .as_array()
                .unwrap()
                .len(),
            7
        );
    }
    #[test]
    fn import_v1() {
        let dir = env::temp_dir().join(id());
        let pack = dir.join("한글 bundle");
        fs::create_dir_all(pack.join("media")).unwrap();
        let manifest = pack.join("mascot.json");
        fs::write(pack.join("media/a.png"), b"abc").unwrap();
        let mut m = json!({"format":"codex-mascot","version":1,"mascot":{"name":"demo","coverImage":"media/a.png","states":{"idle":{"image":"media/a.png"}}}});
        fs::write(&manifest, m.to_string()).unwrap();
        let imported = install(preview(&manifest).unwrap(), &dir).unwrap();
        assert_eq!(imported["coverImage"], imported["states"]["idle"]["image"]);
        assert_eq!(
            fs::read(imported["coverImage"].as_str().unwrap()).unwrap(),
            b"abc"
        );
        fs::write(dir.join("outside.png"), b"abc").unwrap();
        m["mascot"]["coverImage"] = json!("../outside.png");
        fs::write(&manifest, m.to_string()).unwrap();
        assert!(preview(&manifest).is_err());
        fs::remove_dir_all(dir).unwrap()
    }
}

#[cfg(test)]
mod regression {
    use super::*;
    #[test]
    fn repeated_edit_deduplicates_by_content() {
        let root = env::temp_dir().join(id());
        fs::create_dir(&root).unwrap();
        let a = root.join("a.png");
        let b = root.join("b.png");
        fs::write(&a, "same").unwrap();
        fs::copy(&a, &b).unwrap();
        let library = root.join("library");
        let m = json!({"id":"demo","name":"Demo","states":{"idle":{"image":a}},"coverImage":b});
        let saved = install(m, &library).unwrap();
        assert_eq!(saved["states"]["idle"]["image"], saved["coverImage"]);
        let again = install(saved.clone(), &library).unwrap();
        assert_eq!(saved, again);
        assert_eq!(library.read_dir().unwrap().count(), 1);
        assert_eq!(
            library
                .join("mascot-demo/media")
                .read_dir()
                .unwrap()
                .count(),
            1
        );
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn history_and_disk() {
        let dir = env::temp_dir().join(id());
        let mut a = App {
            data: Arc::new(defaults(Path::new("."))),
            writer: storage::Writer::new(dir.clone()),
            dir: dir.clone(),
            audio: Default::default(),
            history: vec![],
            redo: vec![],
            preview_rx: None,
            worker: None,
            out: CString::default(),
        };
        for i in 1..=102 {
            let mut d = (*a.data).clone();
            d["selected"][0]["volume"] = json!(i);
            a.call("save", d).unwrap();
        }
        let mut d = (*a.data).clone();
        d["settings"]["idle"] = json!(true);
        a.call("save", d).unwrap();
        assert_eq!(a.history.len(), 100);
        let prev = a.call("undo", V::Null).unwrap();
        assert_eq!(prev["selected"][0]["volume"], 101);
        assert_eq!(prev["settings"]["idle"], true);
        a.call("redo", V::Null).unwrap();
        a.writer.flush().unwrap();
        let disk: V = serde_json::from_slice(&fs::read(dir.join("library.json")).unwrap()).unwrap();
        assert_eq!(disk["selected"][0]["volume"], 102);
        fs::remove_dir_all(dir).unwrap();
    }
    #[test]
    fn relocate_windows_library() {
        let root = env::temp_dir().join(id());
        let media = root.join("library/mascot-a/media");
        fs::create_dir_all(&media).unwrap();
        fs::write(media.join("x.png"), "data").unwrap();
        let mut p = json!(r"C:\AgentMascot\library\mascot-a\media\x.png");
        relocate(&mut p, &root);
        assert_eq!(Path::new(p.as_str().unwrap()), media.join("x.png"));
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn legacy_selected_ids() {
        let v = json!({"installed":[{"name":"abc","id":"x","media":"one.png"}],"selectedIds":["x","x"]});
        let d = migrate(v, Path::new("."), Path::new("/tmp")).unwrap();
        assert_ne!(d["selected"][0]["id"], d["selected"][1]["id"]);
        assert_eq!(
            d["selected"][0]["states"]["running"]["image"],
            json!(Path::new("/tmp").join("one.png"))
        );
    }
    #[test]
    fn cancel_and_failed_import_leave_no_media() {
        let dir = env::temp_dir().join(id());
        fs::create_dir(&dir).unwrap();
        fs::write(dir.join("one.png"), "one").unwrap();
        let v = json!({"format":"codex-mascot","version":1,"mascot":{"name":"demo","coverImage":"one.png","states":{}}});
        fs::write(dir.join("mascot.json"), v.to_string()).unwrap();
        let mut m = preview(&dir).unwrap();
        assert_eq!(dir.read_dir().unwrap().count(), 2);
        m["states"]["idle"]["image"] = json!("absent.png");
        assert!(install(m, &dir).is_err());
        assert_eq!(dir.read_dir().unwrap().count(), 2);
        fs::remove_dir_all(dir).unwrap();
    }
}
