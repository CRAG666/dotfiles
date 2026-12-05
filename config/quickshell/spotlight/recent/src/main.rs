use std::collections::{BinaryHeap, HashMap};
use std::error::Error;
use std::path::{Component, PathBuf};
use std::sync::mpsc;
use std::time::{Duration, SystemTime};
use std::{env, fs};

use ignore::overrides::OverrideBuilder;
use ignore::{DirEntry, WalkBuilder, WalkState};
use jiff::Timestamp;
use percent_encoding::percent_decode_str;
use serde_json::{Value, json};

const RECENT_ROOTS: [&str; 6] = [
    "Documents",
    "Desktop",
    "Downloads",
    "Pictures",
    "Videos",
    "Music",
];
const RECENT_DAYS: u64 = 30;
const SHOWN: usize = 100;

fn add(used: &mut HashMap<PathBuf, Timestamp>, since: Timestamp, path: PathBuf, when: Timestamp) {
    let hidden = path.components().any(
        |part| matches!(part, Component::Normal(name) if name.as_encoded_bytes().starts_with(b".")),
    );
    if when >= since && !hidden {
        let last = used.entry(path).or_insert(when);
        *last = when.max(*last);
    }
}

fn changed(
    entry: Result<DirEntry, ignore::Error>,
    since: SystemTime,
) -> Result<Option<(PathBuf, SystemTime)>, ignore::Error> {
    let entry = entry?;
    if !entry.file_type().is_some_and(|kind| kind.is_file()) {
        return Ok(None);
    }
    let modified = entry.metadata()?.modified()?;
    Ok((modified >= since).then(|| (entry.into_path(), modified)))
}

// what Spotlight opened, what GTK apps recorded and what was saved or downloaded
// into RECENT_ROOTS in the last RECENT_DAYS, newest first, as JSON; hidden paths,
// ignored ones (.gitignore) and partial downloads are left out. The ignore rules
// of every folder make the walk ~100 ms of CPU, so it runs on every core: 16 ms
// to Spotlight against 50 for the Python helper that called fd
fn main() -> Result<(), Box<dyn Error>> {
    let home = PathBuf::from(env::var("HOME")?);
    let since = SystemTime::now() - Duration::from_secs(RECENT_DAYS * 86400);
    let oldest = Timestamp::try_from(since)?;
    let mut used = HashMap::new();

    let picks = env::var_os("XDG_STATE_HOME")
        .map_or_else(|| home.join(".local/state"), PathBuf::from)
        .join("spotlight/picks.json");
    if picks.exists() {
        let picked: HashMap<String, (u64, i64)> =
            serde_json::from_str(&fs::read_to_string(picks)?)?;
        for (key, (_, last)) in picked {
            if let Some(("file" | "content", path)) = key.split_once(':') {
                add(
                    &mut used,
                    oldest,
                    PathBuf::from(path),
                    Timestamp::from_millisecond(last)?,
                );
            }
        }
    }

    let xbel = env::var_os("XDG_DATA_HOME")
        .map_or_else(|| home.join(".local/share"), PathBuf::from)
        .join("recently-used.xbel");
    if xbel.exists() {
        let text = fs::read_to_string(xbel)?;
        for bookmark in roxmltree::Document::parse(&text)?
            .descendants()
            .filter(|node| node.has_tag_name("bookmark"))
        {
            if let Some(path) = bookmark
                .attribute("href")
                .and_then(|href| href.strip_prefix("file://"))
            {
                let stamp = bookmark
                    .attribute("visited")
                    .max(bookmark.attribute("modified"))
                    .unwrap_or_default();
                add(
                    &mut used,
                    oldest,
                    PathBuf::from(&*percent_decode_str(path).decode_utf8()?),
                    stamp.parse()?,
                );
            }
        }
    }

    let roots: Vec<PathBuf> = RECENT_ROOTS
        .iter()
        .map(|name| home.join(name))
        .filter(|root| root.is_dir())
        .collect();
    if let Some((first, rest)) = roots.split_first() {
        let mut walk = WalkBuilder::new(first);
        for root in rest {
            walk.add(root);
        }
        let mut partial = OverrideBuilder::new(&home);
        partial.add("!*.part")?.add("!*.crdownload")?;
        walk.overrides(partial.build()?);
        let (found, files) = mpsc::channel();
        walk.build_parallel().run(|| {
            let found = found.clone();
            Box::new(move |entry| {
                match changed(entry, since) {
                    Ok(Some(file)) => found.send(file).expect("the receiver outlives the walk"),
                    Ok(None) => {}
                    Err(error) => eprintln!("spotlight-recent: {error}"),
                }
                WalkState::Continue
            })
        });
        drop(found);
        for (path, modified) in files {
            add(&mut used, oldest, path, Timestamp::try_from(modified)?);
        }
    }

    // a heap, built in linear time and popped lazily (log n each), so only the
    // files up to the 100th that still exists are ordered and looked at
    let mut newest: BinaryHeap<(Timestamp, PathBuf)> =
        used.into_iter().map(|(path, when)| (when, path)).collect();
    let mut shown = Vec::with_capacity(SHOWN);
    while shown.len() < SHOWN
        && let Some((_, path)) = newest.pop()
    {
        if path.exists() {
            shown.push(json!({ "path": path.to_string_lossy(), "isDir": path.is_dir() }));
        }
    }
    println!("{}", Value::Array(shown));
    Ok(())
}
