// Keep the newest snapshot in memory until the atomic rename succeeds.
use crate::{Result, V, atomic};
use std::{
    fs,
    path::{Path, PathBuf},
    sync::{Arc, mpsc},
    thread,
    time::Duration,
};

type Reply = mpsc::Sender<std::result::Result<(), String>>;
enum Message {
    Write(Arc<V>),
    Flush(Reply),
}
pub struct Writer {
    tx: mpsc::Sender<Message>,
    errors: mpsc::Receiver<String>,
}

fn persist(dir: &Path, value: &V) -> Result<()> {
    let file = dir.join("library.json");
    let bytes = serde_json::to_vec(value)?;
    if let Ok(last) = fs::read(&file) {
        if last == bytes {
            return Ok(());
        }
        if valid(&last) {
            atomic(&dir.join("library.previous.json"), &last)?
        }
    }
    atomic(&file, &bytes)?;
    #[cfg(unix)]
    fs::File::open(dir)?.sync_all()?;
    Ok(())
}
fn valid(raw: &[u8]) -> bool {
    serde_json::from_slice::<V>(raw).is_ok_and(|v| {
        v["installed"].is_array() && v["selected"].is_array() && v["settings"].is_object()
    })
}
pub fn load(file: &Path) -> Result<V> {
    let bytes = fs::read(file)?;
    if let Ok(v) = serde_json::from_slice::<V>(&bytes)
        && v["installed"].is_array()
        && (v["selected"].is_array() || v["selected"].is_null())
    {
        return Ok(v);
    }
    let backup = fs::read(file.with_file_name("library.previous.json"))?;
    if !valid(&backup) {
        return Err("Library and backup are invalid".into());
    }
    atomic(
        &file.with_file_name(format!("library-damaged-{}.json", crate::id())),
        &bytes,
    )?;
    atomic(file, &backup)?;
    Ok(serde_json::from_slice(&backup)?)
}
impl Writer {
    pub fn new(dir: PathBuf) -> Self {
        let (tx, rx) = mpsc::channel();
        let (err, errors) = mpsc::channel();
        thread::spawn(move || {
            let mut pending = None;
            let mut retry = false;
            loop {
                let next = if pending.is_some() {
                    rx.recv_timeout(Duration::from_millis(if retry { 2000 } else { 180 }))
                } else {
                    rx.recv().map_err(|_| mpsc::RecvTimeoutError::Disconnected)
                };
                if let Ok(Message::Write(data)) = next {
                    pending = Some(data);
                    retry = false;
                    continue;
                }
                let result = match pending.as_deref() {
                    Some(value) => persist(&dir, value).map_err(|e| e.to_string()),
                    None => Ok(()),
                };
                match &result {
                    Ok(()) => {
                        pending = None;
                        retry = false
                    }
                    Err(e) if !retry => {
                        retry = true;
                        let _ = err.send(format!("저장 실패 · 자동 재시도 / Retry: {e}"));
                    }
                    _ => {}
                }
                match next {
                    Ok(Message::Flush(done)) => {
                        let _ = done.send(result);
                    }
                    Err(mpsc::RecvTimeoutError::Disconnected) => break,
                    _ => {}
                }
            }
        });
        Self { tx, errors }
    }
    pub fn write(&self, value: &Arc<V>) -> Result<()> {
        self.tx.send(Message::Write(value.clone()))?;
        Ok(())
    }
    pub fn error(&self) -> Option<String> {
        self.errors.try_recv().ok()
    }
    pub fn flush(&self) -> Result<()> {
        let (tx, rx) = mpsc::channel();
        self.tx.send(Message::Flush(tx))?;
        rx.recv()??;
        Ok(())
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn failed_write_retry_and_backup() {
        let dir = std::env::temp_dir().join(crate::id());
        fs::write(&dir, "blocked").unwrap();
        let writer = Writer::new(dir.clone());
        let v = Arc::new(serde_json::json!({"settings":{},"selected":[],"installed":[]}));
        writer.write(&v).unwrap();
        assert!(writer.flush().is_err());
        fs::remove_file(&dir).unwrap();
        writer.flush().unwrap();
        let mut second = (*v).clone();
        second["sort"] = 1.into();
        writer.write(&Arc::new(second)).unwrap();
        writer.flush().unwrap();
        let file = dir.join("library.json");
        fs::write(&file, "truncated").unwrap();
        assert_eq!(load(&file).unwrap(), *v);
        assert_eq!(dir.read_dir().unwrap().count(), 3);
        fs::remove_dir_all(dir).unwrap()
    }
}
