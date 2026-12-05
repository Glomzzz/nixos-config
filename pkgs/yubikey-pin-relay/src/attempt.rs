//! Replay guard: claim_attempt in pinentry.py. Nonsecret attempt metadata is written before an
//! automatic submission, and a second one needs a new identity or a larger signature counter.

use std::io::{self, Write};
use std::path::Path;

use serde_json::{json, Value};

use crate::assuan::invalid;
use crate::card::Device;
use crate::files::{self, Version};

/// True when the automatic submission may proceed. Every failure refuses, as in pinentry.py.
pub fn claim(
    runtime: &Path,
    serial: &str,
    device: &Device,
    version: Version,
    counter: Option<u128>,
) -> bool {
    claim_inner(runtime, serial, device, version, counter).unwrap_or(false)
}

fn claim_inner(
    runtime: &Path,
    serial: &str,
    device: &Device,
    version: Version,
    counter: Option<u128>,
) -> io::Result<bool> {
    files::private_directory(runtime)?;
    let directory = runtime.join("yubikey-pin");
    files::create_private_dir(&directory)?;
    files::private_directory(&directory)?;
    let lock = files::open_lock(&directory.join("lock"))?;
    files::lock_exclusive(&lock)?;

    let path = directory.join("attempt.json");
    let previous: Option<Value> = match files::private_file(&path, 2048) {
        Ok((data, _)) => {
            let value: Value =
                serde_json::from_slice(&data).map_err(|_| invalid("attempt.json is not JSON"))?;
            if value.is_null() {
                None
            } else {
                Some(value)
            }
        }
        Err(error) if error.kind() == io::ErrorKind::NotFound => None,
        Err(error) => return Err(error),
    };

    if let Some(previous) = previous {
        let Some(object) = previous.as_object() else {
            return Ok(false);
        };
        let keys = ["serial", "device", "secret_version", "counter"];
        if object.len() != keys.len() || !keys.iter().all(|key| object.contains_key(*key)) {
            return Ok(false);
        }
        let same_identity = object["serial"] == json!(serial)
            && object["device"] == json!([device.name, device.bus, device.devnum])
            && object["secret_version"] == json!(version);
        if same_identity {
            let Some(counter) = counter else {
                return Ok(false);
            };
            let old = match &object["counter"] {
                Value::Number(number) => match number.as_i64() {
                    Some(old) => old,
                    None => return Ok(false),
                },
                Value::Bool(flag) => i64::from(*flag),
                _ => return Ok(false),
            };
            if i128::try_from(counter).map_or(true, |counter| counter <= i128::from(old)) {
                return Ok(false);
            }
        }
    }

    let body = format!(
        "{{\"serial\": {}, \"device\": [{}, {}, {}], \"secret_version\": [{}, {}, {}], \"counter\": {}}}",
        json_string(serial),
        json_string(&device.name),
        device.bus,
        device.devnum,
        version[0],
        version[1],
        version[2],
        counter.map_or_else(|| "null".to_string(), |counter| counter.to_string()),
    );
    let mut file = files::open_private_write(&path)?;
    file.write_all(body.as_bytes())?;
    file.flush()?;
    Ok(true)
}

fn json_string(text: &str) -> String {
    serde_json::to_string(text).unwrap_or_else(|_| "\"\"".to_string())
}
