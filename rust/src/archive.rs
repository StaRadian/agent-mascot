use crate::{Result, V, id};
use std::{collections::HashSet, fs, path::Path};

fn remember(value: &V, keep: &mut HashSet<String>) {
    match value {
        V::Object(obj) => {
            for v in obj.values() {
                remember(v, keep)
            }
        }
        V::Array(a) => {
            for v in a {
                remember(v, keep)
            }
        }
        V::String(s) => {
            if let Some(name) = Path::new(s).file_name().and_then(|n| n.to_str()) {
                keep.insert(name.to_owned());
            }
        }
        _ => {}
    }
}

// Protect references shared across copies, undo history and portable manifests.
pub fn unused<'a>(root: &Path, snapshots: impl Iterator<Item = &'a V>) -> Result<usize> {
    let library = root.join("library");
    if !library.exists() {
        return Ok(0);
    }
    if library.is_symlink() {
        return Err("Unexpected library link".into());
    }
    let mut keep = HashSet::new();
    for v in snapshots {
        remember(v, &mut keep)
    }
    let mut manifests = vec![
        root.join("library.previous.json"),
        root.join("library.json"),
    ];
    let mut dirs = Vec::new();
    for item in fs::read_dir(&library)? {
        let item = item?;
        if item.file_type()?.is_dir() && item.file_name().to_string_lossy().starts_with("mascot-") {
            manifests.push(item.path().join("mascot.json"));
            let media = item.path().join("media");
            if media.is_dir() && !media.is_symlink() {
                dirs.push(media)
            }
        }
    }
    for path in manifests {
        if path.try_exists()? {
            remember(&serde_json::from_slice(&fs::read(path)?)?, &mut keep)
        }
    }
    let archive = root.join(format!("unused-{}", id()));
    let mut count = 0;
    for dir in dirs {
        for item in fs::read_dir(dir)? {
            let item = item?;
            let file = item.path();
            let Some(name) = file.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let Some((stem, _)) = name.split_once('.') else {
                continue;
            };
            if stem.len() != 64
                || !stem.bytes().all(|b| b.is_ascii_hexdigit())
                || keep.contains(name)
                || !item.file_type()?.is_file()
                || crate::hash_file(&file)? != stem
            {
                continue;
            }
            if count == 0 {
                fs::create_dir(&archive)?
            }
            let target = archive.join(file.strip_prefix(&library)?);
            fs::create_dir_all(target.parent().unwrap())?;
            fs::rename(file, target)?;
            count += 1;
        }
    }
    Ok(count)
}
#[test]
fn protects_history_and_backup() {
    let root = std::env::temp_dir().join(id());
    let dir = root.join("library/mascot-test/media");
    fs::create_dir_all(&dir).unwrap();
    let files = ["old", "backup", "unused"].map(|s| {
        let p = dir.join(s);
        fs::write(&p, s).unwrap();
        let f = dir.join(format!("{}.png", crate::hash_file(&p).unwrap()));
        fs::rename(p, &f).unwrap();
        f
    });
    fs::write(
        root.join("library.previous.json"),
        serde_json::to_vec(&files[1]).unwrap(),
    )
    .unwrap();
    fs::write(dir.join("custom.png"), "user").unwrap();
    assert_eq!(
        unused(&root, [&serde_json::json!(files[0])].into_iter()).unwrap(),
        1
    );
    assert!(
        files[0].exists()
            && files[1].exists()
            && !files[2].exists()
            && dir.join("custom.png").exists()
    );
    assert!(
        walkdir::WalkDir::new(&root)
            .into_iter()
            .flatten()
            .any(|e| e.file_name() == files[2].file_name().unwrap())
    );
    fs::remove_dir_all(root).unwrap();
}
