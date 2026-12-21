// Keep the output stream alive across alerts. Decode short clips on a worker.
use rodio::{Decoder, OutputStream, Sink, Source, buffer::SamplesBuffer};
use serde_json::Value;
use std::{collections::HashMap, fs::File, io::BufReader, sync::mpsc, thread, time::SystemTime};
type Clip = SamplesBuffer<f32>;
type Cache = HashMap<String, (SystemTime, Clip)>;
fn decode(path: &str, cache: &mut Cache) -> Option<Clip> {
    let f = File::open(path).ok()?;
    let meta = f.metadata().ok()?;
    let time = meta.modified().ok()?;
    if let Some((t, clip)) = cache.get(path)
        && *t == time
    {
        return Some(clip.clone());
    }
    if meta.len() > 8 * 1024 * 1024 {
        return None;
    }
    let src = Decoder::new(BufReader::new(f)).ok()?;
    let (channels, rate) = (src.channels(), src.sample_rate());
    let samples = src
        .convert_samples::<f32>()
        .take(2_000_001)
        .collect::<Vec<_>>();
    if samples.len() > 2_000_000 || samples.is_empty() {
        return None;
    }
    let clip = SamplesBuffer::new(channels, rate, samples);
    if cache.len() >= 16 {
        cache.clear()
    }
    cache.insert(path.into(), (time, clip.clone()));
    Some(clip)
}
enum Command {
    Warm(String),
    Play(String, Value),
    Stop(String),
}
#[derive(Default)]
pub struct Boost {
    tx: Option<mpsc::Sender<Command>>,
    errors: Option<mpsc::Receiver<String>>,
}
impl Boost {
    fn send(&mut self, cmd: Command) {
        let tx = self.tx.get_or_insert_with(|| {
            let (tx, rx) = mpsc::channel();
            let (errors, results) = mpsc::channel();
            self.errors = Some(results);
            thread::spawn(move || {
                let mut output = None;
                let mut cache = Cache::new();
                let mut playing = HashMap::<String, Sink>::new();
                for cmd in rx {
                    playing.retain(|_, s| !s.empty());
                    match cmd {
                        Command::Warm(p) => {
                            decode(&p, &mut cache);
                        }
                        Command::Stop(id) => {
                            playing.remove(&id);
                        }
                        Command::Play(id, v) => {
                            let Some(path) = v["path"].as_str() else {
                                continue;
                            };
                            if output.is_none() {
                                output = OutputStream::try_default().ok()
                            }
                            let Some(sink) =
                                output.as_ref().and_then(|(_, h)| Sink::try_new(h).ok())
                            else {
                                let _ = errors.send("Audio output unavailable".into());
                                continue;
                            };
                            sink.set_volume(v["gain"].as_f64().unwrap_or(1.).clamp(0., 2.) as f32);
                            sink.set_speed(v["speed"].as_f64().unwrap_or(1.).clamp(0.25,3.) as f32);
                            if v["video"] != true
                                && let Some(clip) = decode(path, &mut cache)
                            {
                                sink.append(clip)
                            } else if let Some(stream) = File::open(path)
                                .ok()
                                .and_then(|f| Decoder::new(BufReader::new(f)).ok())
                            {
                                sink.append(stream)
                            } else {
                                let _ = errors.send(format!("Audio decode failed: {path}"));
                                continue;
                            }
                            playing.insert(id, sink);
                        }
                    }
                }
            });
            tx
        });
        let _ = tx.send(cmd);
    }
    pub fn warm(&mut self, data: &Value) {
        let mut seen = std::collections::HashSet::new();
        for m in data["selected"].as_array().into_iter().flatten() {
            for key in crate::STATES {
                let s = &m["states"][key];
                for p in s["sounds"]
                    .as_array()
                    .into_iter()
                    .flatten()
                    .chain([&s["sound"]])
                    .filter_map(Value::as_str)
                {
                    if seen.len() < 16 && seen.insert(p) {
                        self.send(Command::Warm(p.into()))
                    }
                }
            }
        }
    }
    pub fn start(&mut self, v: &Value) -> Option<String> {
        let id = crate::id();
        self.send(Command::Play(id.clone(), v.clone()));
        Some(id)
    }
    pub fn stop(&mut self, id: &str) {
        self.send(Command::Stop(id.into()))
    }
    pub fn error(&self) -> Option<String> {
        self.errors.as_ref()?.try_recv().ok()
    }
}
#[cfg(test)]
mod tests {
    #[test]
    fn decode_clip() {
        let mut c = super::Cache::new();
        for _ in 0..2 {
            assert!(super::decode("assets/MasCat/audio/meow_01.wav", &mut c).is_some())
        }
        assert_eq!(c.len(), 1)
    }
}
