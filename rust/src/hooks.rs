// Optional agent integration. The stdin payload stays in the short-lived hook
// process; only event metadata reaches the desktop via a local datagram.
use super::{Result, V, atomic, id, json};
use std::{
    env, fs,
    io::{self, Read},
    path::Path,
};

#[cfg(unix)]
use super::home;
#[cfg(windows)]
pub use crate::win_events::{Inbox, listen};
#[cfg(unix)]
pub use std::os::unix::net::UnixDatagram as Inbox;
#[cfg(unix)]
fn socket() -> std::path::PathBuf {
    home("XDG_RUNTIME_DIR", ".cache").join("agent-mascot.events")
}
#[cfg(unix)]
pub fn listen() -> Option<Inbox> {
    let path = socket();
    if path.exists() {
        let probe = Inbox::unbound().ok()?;
        if probe.connect(&path).is_ok() {
            return None;
        }
        fs::remove_file(&path).ok()?;
    }
    let sock = Inbox::bind(path).ok()?;
    sock.set_nonblocking(true).ok()?;
    Some(sock)
}
fn metadata(agent: &str, v: &V) -> Option<V> {
    if !matches!(agent, "codex" | "claude") {
        return None;
    }
    let state = match v["hook_event_name"].as_str()? {
        "UserPromptSubmit" => "running",
        "PermissionRequest" | "Notification" => "needsAttention",
        "PreToolUse"
            if v["tool_name"].as_str().is_some_and(|n| {
                n.contains("request_user_input") || matches!(n, "AskUserQuestion" | "ExitPlanMode")
            }) =>
        {
            "needsAttention"
        }
        "PostToolUse" => "resolved",
        "Interrupt" => "interrupted",
        "Stop" => "completed",
        "SessionEnd" => "idle",
        _ => return None,
    };
    let sid = v["session_id"].as_str()?;
    Some(
        json!({"agent":agent,"state":state,"id":format!("{agent}:{sid}"),"cwd":v["cwd"].as_str().unwrap_or_default()}),
    )
}
pub fn forward(agent: &str) -> Result<()> {
    #[cfg(unix)]
    let sock = {
        let sock = Inbox::unbound()?;
        sock.set_nonblocking(true)?;
        sock.connect(socket())?;
        sock
    };
    let v: V = serde_json::from_reader(io::stdin().take(8 * 1024 * 1024))?;
    if let Some(m) = metadata(agent, &v) {
        let bytes = serde_json::to_vec(&m)?;
        #[cfg(unix)]
        sock.send(&bytes)?;
        #[cfg(windows)]
        crate::win_events::send(&bytes)?;
    }
    Ok(())
}
fn merge(doc: &mut V, agent: &str, exe: &Path, enable: bool) -> Result<()> {
    if !doc.is_object() {
        return Err("Expected JSON object".into());
    }
    if doc.get("hooks").is_none() {
        doc["hooks"] = json!({})
    }
    let hooks = doc["hooks"].as_object_mut().ok_or("Invalid hooks")?;
    #[cfg(windows)]
    let cmd = format!("\"{}\" --hook {agent}", exe.display());
    #[cfg(unix)]
    let cmd = format!(
        "'{}' --hook {agent}",
        exe.to_string_lossy().replace('\'', "'\"'\"'")
    );
    for name in [
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "Stop",
        "SessionEnd",
        "PermissionRequest",
        "Interrupt",
        "Notification",
    ] {
        if (agent == "claude" && matches!(name, "PermissionRequest" | "Interrupt"))
            || (agent == "codex" && name == "Notification")
        {
            continue;
        }
        if !enable && !hooks.contains_key(name) {
            continue;
        }
        let groups = hooks
            .entry(name)
            .or_insert(json!([]))
            .as_array_mut()
            .ok_or("Expected hook groups")?;
        groups.retain(|g| {
            g["hooks"]
                .as_array()
                .is_none_or(|l| l.len() != 1 || l[0]["command"] != cmd)
        });
        if enable {
            let mut group = json!({"hooks":[{"type":"command","command":cmd,"timeout":3}]});
            if name == "PreToolUse" {
                group["matcher"] = json!(if agent == "claude" {
                    "AskUserQuestion|ExitPlanMode"
                } else {
                    ".*request_user_input.*"
                })
            }
            groups.push(group);
        } else if groups.is_empty() {
            hooks.remove(name);
        }
    }
    Ok(())
}
pub fn configure(agent: &str, dir: &Path, enable: bool) -> Result<()> {
    let file = dir.join(match agent {
        "codex" => "hooks.json",
        "claude" => "settings.json",
        _ => return Err("unknown agent".into()),
    });
    if !dir.is_dir() || file.is_symlink() {
        return Err("Check the agent data directory".into());
    }
    if !enable && !file.exists() {
        return Ok(());
    }
    let original = if file.exists() {
        fs::read(&file)?
    } else {
        b"{}".to_vec()
    };
    let mut doc: V = serde_json::from_slice(&original)?;
    let before = doc.clone();
    merge(&mut doc, agent, &env::current_exe()?, enable)?;
    if doc != before {
        if file.exists() {
            if fs::read(&file)? != original {
                return Err("Settings changed; retry".into());
            }
            fs::copy(
                &file,
                file.with_extension(format!("json.mascot-backup-{}", id())),
            )?;
        }
        atomic(&file, &serde_json::to_vec_pretty(&doc)?)?;
    }
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn preserves_agent_hooks() {
        let mut cfg =
            json!({"other":true,"hooks":{"Stop":[{"hooks":[{"command":"something else"}]}]}});
        let original = cfg.clone();
        let exe = Path::new("/opt/Agent Mascot/agent-mascot");
        for _ in 0..2 {
            merge(&mut cfg, "codex", exe, true).unwrap()
        }
        assert_eq!(cfg["hooks"]["Stop"].as_array().unwrap().len(), 2);
        merge(&mut cfg, "codex", exe, false).unwrap();
        assert_eq!(cfg, original);
    }
    #[test]
    fn strips_prompt() {
        let v = metadata(
            "claude",
            &json!({"hook_event_name":"Notification","session_id":"abc","prompt":"SECRET"}),
        )
        .unwrap();
        assert_eq!(v["state"], "needsAttention");
        assert!(!v.to_string().contains("SECRET"))
    }
}
