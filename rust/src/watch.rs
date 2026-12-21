use serde_json::{Value as V, json};
use std::{
    collections::{HashMap, HashSet},
    fs::File,
    io::{self, BufRead, BufReader, Read, Seek, SeekFrom},
    path::{Path, PathBuf},
    sync::mpsc,
    thread,
    time::{Duration, SystemTime},
};
use walkdir::WalkDir;

#[derive(Default)]
struct Tail {
    offset: u64,
    more: bool,
    inode: u64,
    id: String,
    cwd: String,
    request: String,
    title: String,
    questions: HashMap<String, bool>,
    turn: String,
    state: String,
    batch: Vec<&'static str>,
}
fn string(v: &V) -> &str {
    v.as_str().unwrap_or_default()
}
impl Tail {
    fn event(&mut self, row: &V, claude: bool) -> Option<&'static str> {
        let p = &row["payload"];
        let kind = string(&row["type"]);
        if let Some(t) = row["customTitle"]
            .as_str()
            .or_else(|| row["summary"].as_str())
            .or_else(|| p["thread_name"].as_str())
        {
            self.title = t.chars().take(100).collect()
        }
        if self.title.is_empty() {
            let title = if claude && kind == "user" {
                row["message"]["content"].as_str()
            } else if p["type"] == "user_message" {
                p["message"].as_str()
            } else {
                None
            };
            if let Some(t) = title {
                self.title = t
                    .lines()
                    .next()
                    .unwrap_or_default()
                    .chars()
                    .take(60)
                    .collect()
            }
        }
        if claude {
            if ["isSidechain", "isMeta", "isCompactSummary"]
                .iter()
                .any(|k| row[*k] == true)
            {
                return None;
            }
            if let Some(s) = row["sessionId"].as_str() {
                self.id = s.into()
            }
            if let Some(s) = row["cwd"].as_str() {
                self.cwd = s.into()
            }
            let msg = &row["message"];
            return match kind {
                "user" => {
                    let c = &msg["content"];
                    let txt = c.as_str().or_else(|| {
                        c.as_array()?.iter().find(|x| x["type"] == "text")?["text"].as_str()
                    })?;
                    if txt.starts_with("[Request interrupted by user") {
                        Some("interrupted")
                    } else {
                        Some("running")
                    }
                }
                "assistant" => {
                    let id = string(&row["requestId"]);
                    if !id.is_empty() && id == self.request {
                        return None;
                    }
                    self.request = id.into();
                    match string(&msg["stop_reason"]) {
                        "end_turn" | "stop_sequence" => Some("completed"),
                        _ if row["isApiErrorMessage"] == true => Some("failed"),
                        _ => None,
                    }
                }
                _ => None,
            };
        }
        if kind == "session_meta" {
            self.id = string(&p["id"]).into();
            self.cwd = string(&p["cwd"]).into();
            return None;
        }
        let ty = string(&p["type"]);
        if kind == "response_item" {
            let call = p["call_id"].as_str()?;
            let name = string(&p["name"]).trim_start_matches("functions.");
            match ty {
                "function_call"
                    if matches!(name, "request_user_input" | "request_user_input_async") =>
                {
                    if self
                        .questions
                        .insert(call.into(), name.ends_with("_async"))
                        .is_none()
                    {
                        return Some("needsAttention");
                    }
                }
                "function_call_output" => {
                    if *self.questions.get(call)?
                        && serde_json::from_str::<V>(string(&p["output"]))
                            .is_ok_and(|o| o["accepted"] == true)
                    {
                        return None;
                    }
                    self.questions.remove(call);
                    if self.questions.is_empty() {
                        return Some("running");
                    }
                }
                _ => {}
            }
            return None;
        }
        if kind != "event_msg" {
            return None;
        }
        let turn = string(&p["turn_id"]);
        match ty {
            "task_started" => {
                self.turn = turn.into();
                self.questions.clear();
                Some("running")
            }
            "user_message" if self.questions.values().any(|b| *b) => {
                self.questions.retain(|_, a| !*a);
                self.questions.is_empty().then_some("running")
            }
            "task_complete" | "turn_aborted" | "turn_failed" => {
                if !turn.is_empty() && !self.turn.is_empty() && self.turn != turn {
                    return None;
                }
                self.questions.clear();
                Some(match ty {
                    "turn_aborted" => "interrupted",
                    "turn_failed" => "failed",
                    _ => "completed",
                })
            }
            "approval_request" | "request_user_input" => Some("needsAttention"),
            _ => None,
        }
    }
    fn read(
        &mut self,
        path: &Path,
        claude: bool,
        replay: bool,
    ) -> io::Result<Option<&'static str>> {
        self.batch.clear();
        let mut f = File::open(path)?;
        let meta = f.metadata()?;
        #[cfg(unix)]
        let identity = std::os::unix::fs::MetadataExt::ino(&meta);
        #[cfg(windows)]
        let identity = {
            use std::os::windows::io::AsRawHandle;
            use windows_sys::Win32::Storage::FileSystem::{
                BY_HANDLE_FILE_INFORMATION, GetFileInformationByHandle,
            };
            let mut info = BY_HANDLE_FILE_INFORMATION::default();
            if unsafe { GetFileInformationByHandle(f.as_raw_handle(), &mut info) } == 0 {
                return Err(io::Error::last_os_error());
            }
            (u64::from(info.nFileIndexHigh) << 32) | u64::from(info.nFileIndexLow)
        };
        if self.inode != identity || self.offset > meta.len() {
            *self = Self::default();
            self.inode = identity
        }
        if meta.len() == self.offset {
            return Ok(None);
        }
        f.seek(SeekFrom::Start(self.offset))?;
        let mut reader = BufReader::new(f);
        let mut latest = None;
        let mut buf = Vec::new();
        // First scan reads only the header. Never replay old prompts or results.
        for _ in 0..if replay { 12 } else { 1024 } {
            buf.clear();
            let n = reader
                .by_ref()
                .take(8 * 1024 * 1024)
                .read_until(b'\n', &mut buf)?;
            if n == 0 {
                break;
            }
            if buf.last() != Some(&b'\n') {
                if n == 8 * 1024 * 1024 {
                    self.offset += n as u64;
                    continue;
                }
                break;
            }
            self.offset += n as u64;
            if let Ok(v) = serde_json::from_slice::<V>(&buf) {
                if let Some(s) = self.event(&v, claude) {
                    if self.state != s || s == "running" {
                        if !replay {
                            self.batch.push(s)
                        }
                        latest = Some(s)
                    }
                    self.state = s.to_string();
                }
                if replay && !self.cwd.is_empty() && !self.title.is_empty() {
                    break;
                }
            }
        }
        if replay {
            self.offset = meta.len();
            return Ok(None);
        }
        self.more = self.offset < meta.len();
        Ok(latest)
    }
}
#[derive(Default)]
struct Monitor {
    tails: HashMap<PathBuf, Tail>,
    since: Option<SystemTime>,
    titles_mtime: Option<SystemTime>,
    titles: HashMap<String, String>,
    active: HashMap<String, SystemTime>,
    index: HashMap<PathBuf, (SystemTime, &'static str)>,
    changes: Option<mpsc::Receiver<PathBuf>>,
    next_refresh: Option<SystemTime>,
    pending: Vec<V>,
    states: HashMap<String, (String, SystemTime)>,
    socket: Option<crate::hooks::Inbox>,
}
impl Monitor {
    fn scan(&mut self, cfg: &V) -> V {
        let now = SystemTime::now();
        let mut dirty = HashSet::new();
        if let Some(rx) = &self.changes {
            dirty.extend(rx.try_iter());
        }
        let refresh = self.changes.is_none() || self.next_refresh.is_none_or(|t| now >= t);
        let mut first_packet = [0u8; 8192];
        let first = self
            .socket
            .as_ref()
            .and_then(|sock| sock.recv(&mut first_packet).ok());
        if !refresh
            && dirty.is_empty()
            && first.is_none()
            && self.pending.is_empty()
            && !self.tails.values().any(|t| t.more)
            && !self
                .active
                .values()
                .any(|t| t.elapsed().is_ok_and(|d| d.as_secs() >= 300))
        {
            return V::Null;
        }
        if refresh {
            self.index.clear();
            self.next_refresh = Some(now + Duration::from_secs(60));
            for (key, dir) in [("codex", "sessions"), ("claude", "projects")] {
                let root = string(&cfg[key]);
                if root.is_empty() {
                    continue;
                }
                for f in WalkDir::new(Path::new(root).join(dir))
                    .max_depth(if key == "claude" { 2 } else { 5 })
                    .into_iter()
                    .flatten()
                {
                    if f.file_type().is_file()
                        && f.path().extension().is_some_and(|s| s == "jsonl")
                        && let Some(time) = f.metadata().ok().and_then(|m| m.modified().ok())
                    {
                        self.index.insert(f.into_path(), (time, key));
                    }
                }
            }
        } else {
            for p in &dirty {
                let codex = p.starts_with(Path::new(string(&cfg["codex"])).join("sessions"));
                if !codex
                    && p.strip_prefix(Path::new(string(&cfg["claude"])).join("projects"))
                        .map_or(true, |r| r.components().count() > 2)
                {
                    continue;
                }
                if let Ok(meta) = p.symlink_metadata()
                    && meta.is_file()
                    && let Ok(t) = meta.modified()
                {
                    self.index
                        .insert(p.clone(), (t, if codex { "codex" } else { "claude" }));
                } else {
                    self.index.remove(p);
                }
            }
        }
        let names = Path::new(string(&cfg["codex"])).join("session_index.jsonl");
        if (refresh || !dirty.is_empty())
            && let Ok(time) = names.metadata().and_then(|m| m.modified())
            && self.titles_mtime != Some(time)
            && let Ok(f) = File::open(names)
        {
            self.titles_mtime = Some(time);
            for line in BufReader::new(f).lines().map_while(Result::ok) {
                if let Ok(v) = serde_json::from_str::<V>(&line)
                    && let (Some(id), Some(t)) = (v["id"].as_str(), v["thread_name"].as_str())
                {
                    self.titles.insert(id.into(), t.chars().take(100).collect());
                }
            }
        }
        let mut files: Vec<_> = self.index.iter().map(|(p, (t, a))| (*t, p, *a)).collect();
        files.sort_unstable_by_key(|a| std::cmp::Reverse(a.0));
        let limit = cfg["recent"].as_u64().unwrap_or(100).clamp(1, 1000);
        let mut counts = [0, 0];
        files.retain(|(_, path, agent)| {
            let n = &mut counts[usize::from(*agent == "claude")];
            *n += 1;
            *n <= limit
                || self
                    .tails
                    .get(*path)
                    .is_some_and(|t| self.active.contains_key(&format!("{agent}:{}", t.id)))
        });
        let mut seen = HashSet::new();
        let mut projects = Vec::new();
        let mut candidates = Vec::new();
        for (time, path, agent) in files {
            seen.insert(path.clone());
            let replay =
                !self.tails.contains_key(path) && self.since.is_none_or(|start| time < start);
            let tail = self.tails.entry(path.clone()).or_default();
            let before = tail.offset;
            tail.batch.clear();
            let _status = if refresh || before == 0 || dirty.contains(path) || tail.more {
                tail.read(path, agent == "claude", replay).ok().flatten()
            } else {
                None
            };
            if tail.id.is_empty() || tail.cwd.is_empty() {
                continue;
            }
            let key = format!("{agent}:{}", tail.id);
            if tail.offset != before
                && let Some(t) = self.active.get_mut(&key)
            {
                *t = now
            }
            let title = self.titles.get(&tail.id).unwrap_or(&tail.title);
            projects.push(json!({"id":key,"cwd":tail.cwd,"agent":agent,"title":title}));
            if !allowed(cfg, &tail.cwd, &key) {
                self.pending.retain(|e| e["id"] != key);
                self.active.remove(&key);
                self.states.remove(&key);
            }
            if allowed(cfg, &tail.cwd, &key) {
                for s in tail.batch.drain(..) {
                    candidates.push(json!({"state":s,"agent":agent,"id":key}))
                }
            }
        }
        let mut received = false;
        if let Some(sock) = &self.socket {
            let mut buf = [0u8; 8192];
            for i in 0..256 {
                let n = if i == 0 {
                    let Some(n) = first else { break };
                    buf[..n].copy_from_slice(&first_packet[..n]);
                    n
                } else {
                    let Ok(n) = sock.recv(&mut buf) else { break };
                    n
                };
                let Ok(mut m) = serde_json::from_slice::<V>(&buf[..n]) else {
                    continue;
                };
                let id = string(&m["id"]);
                let Some(cwd) = projects
                    .iter()
                    .find(|p| p["id"] == id)
                    .map(|p| string(&p["cwd"]))
                    .or_else(|| m["cwd"].as_str())
                    .filter(|p| !p.is_empty())
                else {
                    continue;
                };
                if !allowed(cfg, cwd, id) {
                    continue;
                }
                received = true;
                if m["state"] == "resolved" {
                    if !self.states.get(id).is_some_and(|s| s.0 == "needsAttention")
                        && !candidates
                            .iter()
                            .any(|v| v["id"] == id && v["state"] == "needsAttention")
                    {
                        continue;
                    }
                    m["state"] = json!("running")
                }
                candidates.push(m);
            }
        }
        for (id, time) in &self.active {
            if time.elapsed().is_ok_and(|t| t.as_secs() >= 300) {
                candidates.insert(
                    0,
                    json!({"id":id,"agent":id.split(':').next(),"state":"stale"}),
                );
            }
        }
        for candidate in candidates {
            let id = string(&candidate["id"]);
            let state = string(&candidate["state"]);
            let priority = match state {
                "needsAttention" => 5,
                "failed" => 4,
                "completed" => 3,
                "interrupted" => 2,
                "running" => 1,
                "idle" | "stale" => 0,
                _ => continue,
            };
            if self.states.get(id).is_some_and(|(last, t)| {
                last == state && t.elapsed().is_ok_and(|d| d.as_secs() < 4)
            }) {
                continue;
            }
            self.states.insert(id.into(), (state.into(), now));
            if state == "running" {
                self.active.insert(id.into(), now);
            } else {
                self.active.remove(id);
            }
            // Only supersede live progress. Each terminal result keeps its
            // position within its session, even across several turns in a read.
            self.pending.retain(|e| {
                e["id"] != id
                    || matches!(string(&e["state"]), "completed" | "failed" | "interrupted")
            });
            self.pending.push(
                json!({"id":id,"agent":candidate["agent"],"state":state,"priority":priority}),
            );
        }
        let mut heads = HashSet::new();
        let next = self
            .pending
            .iter()
            .enumerate()
            .filter(|(_, e)| heads.insert(string(&e["id"])))
            .max_by_key(|(i, v)| (v["priority"].as_i64(), std::cmp::Reverse(*i)))
            .map(|(i, _)| i);
        let event = next.map(|i| self.pending.remove(i)).unwrap_or(V::Null);
        for project in &mut projects {
            if let Some((state, _)) = self.states.get(string(&project["id"])) {
                project["status"] = json!(state)
            }
        }
        self.states
            .retain(|_, (_, t)| t.elapsed().is_ok_and(|d| d.as_secs() < 86400));
        self.tails.retain(|p, _| seen.contains(p));
        self.since = Some(now);
        json!({"projects":projects,"event":event,"received":received})
    }
}
fn allowed(cfg: &V, cwd: &str, id: &str) -> bool {
    cfg["excluded"][cwd] != true
        && cfg["excluded"][id] != true
        && (cfg["autoWatch"] != false || cfg["included"][id] == true)
}
pub fn project_preview(cfg: V) -> mpsc::Receiver<V> {
    let (tx, rx) = mpsc::channel();
    thread::spawn(move || {
        let _ = tx.send(Monitor::default().scan(&cfg)["projects"].take());
    });
    rx
}
pub struct Worker {
    pub tx: mpsc::Sender<V>,
    pub rx: mpsc::Receiver<V>,
}
pub fn start(cfg: V) -> Worker {
    spawn(cfg, crate::hooks::listen())
}
fn spawn(mut cfg: V, socket: Option<crate::hooks::Inbox>) -> Worker {
    let (tx, settings) = mpsc::channel::<V>();
    let (output, rx) = mpsc::sync_channel(4);
    thread::spawn(move || {
        let mut monitor = Monitor {
            socket,
            ..Default::default()
        };
        use notify::{RecursiveMode, Watcher};
        'configure: loop {
            let (tx, rx) = mpsc::channel();
            let mut watcher =
                notify::recommended_watcher(move |res: notify::Result<notify::Event>| {
                    if let Ok(event) = res
                        && !event.kind.is_access()
                    {
                        for p in event.paths {
                            if p.extension().is_some_and(|e| e == "jsonl") {
                                let _ = tx.send(p);
                            }
                        }
                    }
                })
                .ok();
            let mut ready = true;
            let mut hook_errors = vec![];
            for (agent, dir) in [("codex", "sessions"), ("claude", "projects")] {
                let root = Path::new(string(&cfg[agent]));
                if !root.is_dir() {
                    continue;
                }
                if cfg["autoHooks"] == true
                    && let Err(err) = crate::hooks::configure(agent, root, true)
                {
                    hook_errors.push(format!("{agent}: {err}"))
                }
                let path = root.join(dir);
                if !path.exists() {
                    continue;
                }
                if !watcher
                    .as_mut()
                    .is_some_and(|w| w.watch(&path, RecursiveMode::Recursive).is_ok())
                {
                    ready = false;
                }
            }
            monitor.changes = ready.then_some(rx);
            monitor.next_refresh = None;
            let mut last = V::Null;
            loop {
                let mut result = monitor.scan(&cfg);
                if !hook_errors.is_empty() {
                    result["hookError"] = json!(hook_errors.join(", "));
                    hook_errors.clear()
                }
                if !result.is_null() && (result != last || !result["event"].is_null()) {
                    last = result.clone();
                    if output.send(result).is_err() {
                        return;
                    }
                }
                match settings.recv_timeout(Duration::from_millis(if ready { 700 } else { 2000 })) {
                    Ok(next) => {
                        if cfg["codex"] != next["codex"] || cfg["claude"] != next["claude"] {
                            monitor = Monitor {
                                socket: monitor.socket.take(),
                                ..Default::default()
                            };
                        }
                        cfg = next;
                        continue 'configure;
                    }
                    Err(mpsc::RecvTimeoutError::Disconnected) => return,
                    _ => {}
                }
            }
        }
    });
    Worker { tx, rx }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn claude_turn() {
        let mut t = Tail::default();
        assert_eq!(
            t.event(
                &json!({"type":"user","message":{"content":[{"type":"tool_result"}]}}),
                true
            ),
            None
        );
        let v = json!({"type":"assistant","message":{"stop_reason":"end_turn"},"requestId":"1"});
        assert_eq!(t.event(&v, true), Some("completed"));
        assert_eq!(t.event(&v, true), None);
    }
    #[test]
    fn async_question() {
        let mut t = Tail::default();
        let call = json!({"type":"response_item","payload":{"type":"function_call","call_id":"q","name":"request_user_input_async"}});
        assert_eq!(t.event(&call, false), Some("needsAttention"));
        assert_eq!(t.event(&json!({"type":"response_item","payload":{"type":"function_call_output","call_id":"q","output":"{\"accepted\":true}"}}),false),None);
        assert_eq!(
            t.event(
                &json!({"type":"event_msg","payload":{"type":"user_message"}}),
                false
            ),
            Some("running")
        );
    }
    #[test]
    fn filters() {
        assert!(!allowed(&json!({"excluded":{"foo":true}}), "foo", "abc"));
        assert!(!allowed(&json!({"autoWatch":false}), "foo", "abc"));
        assert!(allowed(
            &json!({"autoWatch":false,"included":{"abc":true}}),
            "foo",
            "abc"
        ));
    }
    #[test]
    fn partial_lines_and_replay() {
        use std::io::Write;
        let p = std::env::temp_dir().join(format!("agent-mascot-test-{}", std::process::id()));
        let mut f = File::create_new(&p).unwrap();
        let mut t = Tail::default();
        writeln!(
            f,
            "{}",
            json!({"type":"event_msg","payload":{"type":"task_complete"}})
        )
        .unwrap();
        assert_eq!(t.read(&p, false, true).unwrap(), None);
        write!(
            f,
            "{}",
            json!({"type":"event_msg","payload":{"type":"turn_failed"}})
        )
        .unwrap();
        assert_eq!(t.read(&p, false, false).unwrap(), None);
        writeln!(f).unwrap();
        assert_eq!(t.read(&p, false, false).unwrap(), Some("failed"));
        f.set_len(0).unwrap();
        assert_eq!(t.read(&p, false, false).unwrap(), None);
        std::fs::remove_file(p).unwrap()
    }
}

#[cfg(test)]
mod integration {
    use super::*;
    use std::{fs, io::Write};
    #[test]
    fn monitor_two_agents_and_permission_hook() {
        let base = std::env::temp_dir().join(crate::id());
        let codex = base.join("sessions/2026/12/17");
        let claude = base.join("projects/demo");
        fs::create_dir_all(&codex).unwrap();
        fs::create_dir_all(&claude).unwrap();
        let mut c = File::create(codex.join("rollout.jsonl")).unwrap();
        let mut a = File::create(claude.join("claude.jsonl")).unwrap();
        writeln!(
            c,
            "{}",
            json!({"type":"session_meta","payload":{"id":"c","cwd":"/demo"}})
        )
        .unwrap();
        writeln!(
            a,
            "{}",
            json!({"type":"user","sessionId":"a","cwd":"/demo","message":{"content":"hi"}})
        )
        .unwrap();
        #[cfg(unix)]
        let (sender, receiver) = std::os::unix::net::UnixDatagram::pair().unwrap();
        #[cfg(unix)]
        receiver.set_nonblocking(true).unwrap();
        #[cfg(windows)]
        let (mut sender, receiver) = crate::win_events::pair();
        let mut m = Monitor {
            socket: Some(receiver),
            ..Default::default()
        };
        let cfg = json!({"codex":base,"claude":base});
        let first = m.scan(&cfg);
        assert_eq!(first["projects"].as_array().unwrap().len(), 2);
        assert!(first["event"].is_null());
        writeln!(
            c,
            "{}",
            json!({"type":"event_msg","payload":{"type":"task_started","turn_id":"one"}})
        )
        .unwrap();
        assert_eq!(m.scan(&cfg)["event"]["state"], "running");
        let packet =
            serde_json::to_vec(&json!({"agent":"codex","state":"needsAttention","id":"codex:c"}))
                .unwrap();
        #[cfg(unix)]
        sender.send(&packet).unwrap();
        #[cfg(windows)]
        sender.write_all(&packet).unwrap();
        writeln!(
            a,
            "{}",
            json!({"type":"assistant","message":{"stop_reason":"end_turn"}})
        )
        .unwrap();
        assert_eq!(m.scan(&cfg)["event"]["state"], "needsAttention");
        assert_eq!(m.scan(&cfg)["event"]["id"], "claude:a");
        writeln!(
            c,
            "{}",
            json!({"type":"event_msg","payload":{"type":"task_complete","turn_id":"old"}})
        )
        .unwrap();
        assert!(m.scan(&cfg)["event"].is_null());
        writeln!(
            c,
            "{}",
            json!({"type":"event_msg","payload":{"type":"task_complete","turn_id":"one"}})
        )
        .unwrap();
        assert_eq!(m.scan(&cfg)["event"]["state"], "completed");
        assert!(m.scan(&cfg)["event"].is_null());
        fs::remove_dir_all(base).unwrap();
    }
}

#[cfg(test)]
mod checks {
    use super::*;
    #[test]
    fn consecutive_turns() {
        use std::io::Write;
        let root = std::env::temp_dir().join(crate::id());
        let dir = root.join("sessions");
        std::fs::create_dir_all(&dir).unwrap();
        let mut f = File::create(dir.join("rollout.jsonl")).unwrap();
        writeln!(
            f,
            "{}",
            json!({"type":"session_meta","payload":{"id":"abc","cwd":"test"}})
        )
        .unwrap();
        let mut m = Monitor::default();
        let cfg = json!({"codex":root});
        m.scan(&cfg);
        for state in [
            "task_started",
            "task_complete",
            "task_started",
            "turn_failed",
            "task_started",
            "task_complete",
        ] {
            writeln!(
                f,
                "{}",
                json!({"type":"event_msg","payload":{"type":state}})
            )
            .unwrap();
        }
        for expected in ["completed", "failed", "completed"] {
            assert_eq!(m.scan(&cfg)["event"]["state"], expected)
        }
        assert!(m.scan(&cfg)["event"].is_null());
        std::fs::remove_dir_all(root).unwrap()
    }
    #[test]
    fn live_file_event_and_auto_hooks() {
        use std::io::Write;
        let root = std::env::temp_dir().join(crate::id());
        let sessions = root.join("sessions");
        std::fs::create_dir_all(&sessions).unwrap();
        let mut f = File::create(sessions.join("example.jsonl")).unwrap();
        writeln!(
            f,
            "{}",
            json!({"type":"session_meta","payload":{"id":"chat","cwd":"/demo"}})
        )
        .unwrap();
        std::fs::write(
            root.join("session_index.jsonl"),
            json!({"id":"chat","thread_name":"Demo"}).to_string(),
        )
        .unwrap();
        let w = spawn(json!({"codex":root,"autoHooks":true}), None);
        let wait = Duration::from_secs(4);
        let start = w.rx.recv_timeout(wait).unwrap();
        assert_eq!(start["projects"][0]["title"], "Demo");
        assert!(root.join("hooks.json").is_file());
        writeln!(
            f,
            "{}",
            json!({"type":"event_msg","payload":{"type":"turn_failed"}})
        )
        .unwrap();
        assert_eq!(w.rx.recv_timeout(wait).unwrap()["event"]["state"], "failed");
        drop(w);
        std::fs::remove_dir_all(root).unwrap()
    }
    #[test]
    fn recent_preview() {
        let root = std::env::temp_dir().join(crate::id());
        let dir = root.join("sessions");
        std::fs::create_dir_all(&dir).unwrap();
        for n in 0..3 {
            std::fs::write(
                dir.join(format!("{n}.jsonl")),
                format!(
                    "{}\n",
                    json!({"type":"session_meta","payload":{"id":n.to_string(),"cwd":"/demo"}})
                ),
            )
            .unwrap();
        }
        for n in [1, 3, 2] {
            let rows = project_preview(json!({"codex":root,"recent":n}))
                .recv_timeout(Duration::from_secs(3))
                .unwrap();
            assert_eq!(rows.as_array().unwrap().len(), n);
        }
        std::fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn stale_without_completion() {
        let mut m = Monitor::default();
        m.active.insert(
            "codex:stale".into(),
            SystemTime::now() - Duration::from_secs(301),
        );
        let result = m.scan(&json!({}));
        assert_eq!(result["event"]["state"], "stale");
        assert!(m.scan(&json!({}))["event"].is_null());
    }
    #[test]
    #[ignore = "synthetic performance measurement"]
    fn scan_cost() {
        let root = std::env::temp_dir().join(crate::id());
        let dir = root.join("sessions");
        std::fs::create_dir_all(&dir).unwrap();
        for n in 0..3000 {
            std::fs::write(
                dir.join(format!("{n}.jsonl")),
                format!(
                    "{}\n",
                    json!({"type":"session_meta","payload":{"id":n.to_string(),"cwd":"/demo"}})
                ),
            )
            .unwrap()
        }
        let cfg = json!({"codex":root,"recent":100});
        let mut m = Monitor::default();
        m.scan(&cfg);
        for mode in ["full", "idle"] {
            if mode == "idle" {
                m.changes = Some(mpsc::channel().1)
            }
            let start = std::time::Instant::now();
            for _ in 0..50 {
                std::hint::black_box(m.scan(&cfg));
            }
            println!("{mode}: {:?} per scan", start.elapsed() / 50);
        }
        std::fs::remove_dir_all(root).unwrap();
    }
}
