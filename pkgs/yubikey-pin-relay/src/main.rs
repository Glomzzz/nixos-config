//! yubikey-pin-relay: saved card PIN for gpg-agent, as a user service (plans/pinentry-service-design.md).
//!
//!   pinentry --fallback PATH [ARGS...]   gpg-agent's pinentry-program; relays Assuan to the Qt fallback
//!   serve --card-serial S [...]           user service; socket from systemd socket activation
//!   reset [--runtime-dir DIR]             lock-screen hook; forgets the saved PIN

mod assuan;
mod attempt;
mod card;
mod client;
mod files;
mod service;
#[cfg(test)]
mod tests;

fn main() {
    let args: Vec<String> = std::env::args_os()
        .map(|arg| arg.to_string_lossy().into_owned())
        .collect();
    let code = match args.get(1).map(String::as_str) {
        Some("pinentry") => client::run(&args[2..]),
        Some("serve") => service::serve_main(&args[2..]),
        Some("reset") => service::reset_main(&args[2..]),
        _ => {
            eprintln!(
                "usage: yubikey-pin-relay pinentry --fallback PATH [ARGS...] | serve ... | reset"
            );
            2
        }
    };
    std::process::exit(code);
}

/// Value of `--name VALUE` or `--name=VALUE`, first occurrence.
pub fn option(args: &[String], name: &str) -> Option<String> {
    let prefix = format!("{name}=");
    let mut it = args.iter();
    while let Some(arg) = it.next() {
        if let Some(value) = arg.strip_prefix(&prefix) {
            return Some(value.to_string());
        }
        if arg == name {
            return it.next().cloned();
        }
    }
    None
}
