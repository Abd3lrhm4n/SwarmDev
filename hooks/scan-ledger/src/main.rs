//! Copilot hook that stops agents from reading the same file region twice.
//!
//! Wired to `read_file` as a PreToolUse hook only. One invocation both decides
//! and records:
//!
//! - denies a read whose range is already covered by a recorded region of the
//!   same file at the same timestamp, returning the earlier record as context;
//! - otherwise allows the read and records path, line range, and the file's
//!   last-write timestamp before it happens.
//!
//! VS Code fires every registered hook on every tool call regardless of
//! `matcher`, so this process starts once per tool call in the session. That is
//! why it is a native binary: the PowerShell version paid ~2.9s of interpreter
//! startup per call, which across a 500-call session outweighed every read it
//! ever deduplicated.
//!
//! A file that has changed since it was recorded is always readable again, so
//! an implementer can re-read what it just edited. A key that has already been
//! denied once is allowed on the next attempt, so a confused agent can never
//! deadlock against the ledger. Every unexpected input or error allows.
//!
//! Ledger lives at ~/.copilot/scan-ledger/<session_id>.json and is per-session.

use serde_json::{json, Map, Value};
use std::fs::{self, File, OpenOptions, TryLockError};
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::thread;
use std::time::{Duration, Instant, UNIX_EPOCH};

/// A whole-file read is recorded as the widest possible range. Matches the
/// PowerShell hook's `[int]::MaxValue`, so ledgers it wrote stay readable.
const WHOLE_FILE_END: i64 = i32::MAX as i64;

/// .NET ticks (100ns since 0001-01-01) at the Unix epoch. The stamp is stored
/// in .NET ticks for compatibility with ledgers the PowerShell hook wrote.
const UNIX_EPOCH_TICKS: u128 = 621_355_968_000_000_000;

/// Parallel agents share one ledger. Under fan-out, skipping one dedup check is
/// cheaper than stalling the tool call into the hook timeout.
const LOCK_WAIT: Duration = Duration::from_millis(250);

fn main() {
    std::panic::set_hook(Box::new(|_| {}));
    let decision = std::panic::catch_unwind(run).ok().flatten();
    if let Some(output) = decision {
        let mut stdout = io::stdout().lock();
        let _ = stdout.write_all(output.as_bytes());
        let _ = stdout.write_all(b"\n");
        let _ = stdout.flush();
    }
}

/// Returns the deny payload to print, or `None` to allow (print nothing).
fn run() -> Option<String> {
    let mut raw = Vec::new();
    io::stdin().read_to_end(&mut raw).ok()?;
    let text = String::from_utf8_lossy(&raw);
    let text = text.trim_start_matches('\u{feff}').trim();
    if text.is_empty() {
        return None;
    }

    let payload: Value = serde_json::from_str(text).ok()?;
    if payload.get("hook_event_name")?.as_str()? != "PreToolUse" {
        return None;
    }
    if payload.get("tool_name")?.as_str()? != "read_file" {
        return None;
    }

    let input = payload.get("tool_input")?;
    let file_path = input.get("filePath")?.as_str()?;
    if file_path.trim().is_empty() {
        return None;
    }

    let start = as_int(input.get("startLine")).unwrap_or(1);
    let end = as_int(input.get("endLine")).unwrap_or(WHOLE_FILE_END).max(start);

    // Files outside the session's reach, or gone, are never deduplicated.
    let meta = fs::metadata(file_path).ok()?;
    if !meta.is_file() {
        return None;
    }
    let stamp = ticks(&meta)?.to_string();

    let session = sanitize_session(payload.get("session_id").and_then(Value::as_str));
    let key = file_path.to_lowercase();

    let dir = home_dir()?.join(".copilot").join("scan-ledger");
    fs::create_dir_all(&dir).ok()?;
    let ledger_path = dir.join(format!("{session}.json"));
    let _lock = acquire_lock(&dir)?;

    let mut ledger = read_ledger(&ledger_path);

    // A record for a different version of the file is stale; drop it.
    let current = ledger
        .get(&key)
        .filter(|entry| entry.get("stamp").and_then(as_string).as_deref() == Some(stamp.as_str()))
        .cloned();

    let Some(mut entry) = current else {
        ledger.insert(key, new_entry(file_path, &stamp, start, end));
        save_ledger(&ledger_path, &ledger);
        return None;
    };

    let recorded_start = int_field(&entry, "start", 1);
    let recorded_end = int_field(&entry, "end", WHOLE_FILE_END);
    let denials = int_field(&entry, "denials", 0);

    // Escape valve: never deny the same region twice in a row.
    let covered = recorded_start <= start && recorded_end >= end && denials < 1;

    if !covered {
        // Widen the recorded span rather than storing a second overlapping row.
        entry["start"] = json!(recorded_start.min(start));
        entry["end"] = json!(recorded_end.max(end));
        entry["reads"] = json!(int_field(&entry, "reads", 0) + 1);
        ledger.insert(key, entry);
        save_ledger(&ledger_path, &ledger);
        return None;
    }

    entry["denials"] = json!(denials + 1);
    ledger.insert(key, entry);
    save_ledger(&ledger_path, &ledger);

    Some(deny_payload(file_path, recorded_start, recorded_end))
}

fn deny_payload(file_path: &str, start: i64, end: i64) -> String {
    let span = if end == WHOLE_FILE_END {
        "the whole file".to_string()
    } else {
        format!("lines {start}-{end}")
    };
    let reason = format!(
        "Duplicate read blocked: this session already read {span} of {file_path}, and the file has not changed since. \
         Use what you already have (your context bundle, /memories/session/scan-index.md, or the earlier tool result) instead of re-reading. \
         If you genuinely need a region outside {span}, request that range specifically. \
         Repeating this exact read will be allowed but will return nothing new."
    );
    json!({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
            "additionalContext": reason
        }
    })
    .to_string()
}

fn new_entry(path: &str, stamp: &str, start: i64, end: i64) -> Value {
    json!({
        "path": path,
        "stamp": stamp,
        "start": start,
        "end": end,
        "reads": 1,
        "denials": 0
    })
}

/// Accepts a JSON number or a numeric string, clamped to the 32-bit range the
/// PowerShell hook used.
fn as_int(value: Option<&Value>) -> Option<i64> {
    let n = match value? {
        Value::Number(n) => n.as_i64().or_else(|| n.as_f64().map(|f| f as i64))?,
        Value::String(s) => s.trim().parse::<i64>().ok()?,
        _ => return None,
    };
    Some(n.clamp(i32::MIN as i64, WHOLE_FILE_END))
}

fn as_string(value: &Value) -> Option<String> {
    match value {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        _ => None,
    }
}

fn int_field(entry: &Value, name: &str, default: i64) -> i64 {
    as_int(entry.get(name)).unwrap_or(default)
}

fn sanitize_session(raw: Option<&str>) -> String {
    match raw {
        Some(id) if !id.trim().is_empty() => id
            .chars()
            .map(|c| if c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-') { c } else { '_' })
            .collect(),
        _ => "default".to_string(),
    }
}

fn ticks(meta: &fs::Metadata) -> Option<u128> {
    let since_epoch = meta.modified().ok()?.duration_since(UNIX_EPOCH).ok()?;
    Some(since_epoch.as_nanos() / 100 + UNIX_EPOCH_TICKS)
}

/// PowerShell's `$HOME` is `USERPROFILE` on Windows even when `HOME` is set
/// (Git Bash sets it), so prefer it there to keep the ledger in one place.
fn home_dir() -> Option<PathBuf> {
    let primary = if cfg!(windows) { "USERPROFILE" } else { "HOME" };
    std::env::var_os(primary)
        .filter(|v| !v.is_empty())
        .or_else(|| std::env::var_os("HOME").filter(|v| !v.is_empty()))
        .map(PathBuf::from)
}

/// An OS file lock is released when the handle closes, including on crash, so
/// a dead hook can never leave the ledger locked.
fn acquire_lock(dir: &Path) -> Option<File> {
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(dir.join("scan-ledger.lock"))
        .ok()?;
    let deadline = Instant::now() + LOCK_WAIT;
    loop {
        match file.try_lock() {
            Ok(()) => return Some(file),
            Err(TryLockError::WouldBlock) if Instant::now() < deadline => {
                thread::sleep(Duration::from_millis(5));
            }
            Err(_) => return None,
        }
    }
}

fn read_ledger(path: &Path) -> Map<String, Value> {
    let Ok(text) = fs::read_to_string(path) else {
        return Map::new();
    };
    match serde_json::from_str::<Value>(text.trim_start_matches('\u{feff}')) {
        Ok(Value::Object(map)) => map,
        _ => Map::new(),
    }
}

fn save_ledger(path: &Path, ledger: &Map<String, Value>) {
    let Ok(text) = serde_json::to_string_pretty(ledger) else {
        return;
    };
    let tmp = path.with_extension(format!("json.{}.tmp", std::process::id()));
    if fs::write(&tmp, text).is_ok() && fs::rename(&tmp, path).is_err() {
        let _ = fs::remove_file(&tmp);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sanitizes_session_ids() {
        assert_eq!(sanitize_session(Some("ab:c/d e")), "ab_c_d_e");
        assert_eq!(sanitize_session(Some("  ")), "default");
        assert_eq!(sanitize_session(None), "default");
        assert_eq!(sanitize_session(Some("pester-1.2_x")), "pester-1.2_x");
    }

    #[test]
    fn parses_numbers_and_numeric_strings() {
        assert_eq!(as_int(Some(&json!(42))), Some(42));
        assert_eq!(as_int(Some(&json!(" 7 "))), Some(7));
        assert_eq!(as_int(Some(&json!("x"))), None);
        assert_eq!(as_int(Some(&json!(9_999_999_999i64))), Some(WHOLE_FILE_END));
        assert_eq!(as_int(None), None);
    }

    #[test]
    fn describes_whole_file_and_ranges() {
        assert!(deny_payload("f.txt", 1, WHOLE_FILE_END).contains("the whole file"));
        assert!(deny_payload("f.txt", 1, 20).contains("lines 1-20"));
    }
}
