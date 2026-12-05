use std::{env, fs, process::ExitCode};

use motion_remap::{bindings_from_json, Policy};
use serde_json::{json, Value};

fn value(args: &[String], flag: &str) -> Option<String> {
    let index = args.iter().position(|arg| arg == flag)?;
    args.get(index + 1).cloned()
}

fn compile(args: &[String]) -> Result<Value, &'static str> {
    let keys = fs::read(value(args, "--keys").ok_or("missing bindings path")?)
        .map_err(|_| "cannot read bindings")?;
    let policy_text = fs::read_to_string(value(args, "--policy").ok_or("missing policy path")?)
        .map_err(|_| "cannot read policy")?;
    let bindings = bindings_from_json(&keys).map_err(|_| "invalid bindings")?;
    let policy = Policy::parse(&policy_text).map_err(|_| "invalid policy")?;
    policy
        .validate_bindings(&bindings)
        .map_err(|_| "invalid policy")?;
    Ok(
        json!({"version":policy.version,"unknown":"pass","kitty":{"app_ids":policy.kitty.app_ids,"source":policy.kitty.source,"max_age_ms":policy.kitty.max_age_ms},"enable":{"gui":policy.enable.gui,"terminal":policy.enable.terminal},"profiles":policy.profiles}),
    )
}

fn run(args: &[String]) -> Result<String, &'static str> {
    match args.first().map(String::as_str) {
        Some("check") => {
            compile(args)?;
            Ok("{\"valid\":true}".to_string())
        }
        Some("compile") => {
            serde_json::to_string(&compile(args)?).map_err(|_| "cannot encode policy")
        }
        _ => Err("expected check or compile mode"),
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    match run(&args) {
        Ok(output) => {
            println!("{output}");
            ExitCode::SUCCESS
        }
        Err(error) => {
            eprintln!("motion-remap: {error}");
            ExitCode::from(2)
        }
    }
}
