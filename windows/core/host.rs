// OpenFlux Windows process host. Configuration travels through stdin, never argv.
use std::io::{self, BufRead};
use csqtt_core::{ClientConfig, set_events_enabled};
use tokio_util::sync::CancellationToken;

fn main() -> anyhow::Result<()> {
    if std::env::args().any(|a| a == "--version") {
        println!("OpenFlux Windows 1.1.0 | CSQTT-WIRE-3");
        return Ok(());
    }
    #[cfg(windows)] csqtt_core::tun_win::teardown();
    if std::env::args().any(|a| a == "--repair") { return Ok(()); }
    let rt = tokio::runtime::Builder::new_multi_thread().enable_all().build()?;
    let mut line = String::new();
    io::stdin().read_line(&mut line)?;
    if line.len() > 65536 { anyhow::bail!("Configuration is too large"); }
    let v: serde_json::Value = serde_json::from_str(&line)?;
    let field = |key: &str| v[key].as_str().unwrap_or_default().to_owned();
    if field("token").trim().is_empty() { anyhow::bail!("Sign in to VK before connecting"); }
    let config = ClientConfig {
        peer: field("peer"), password: field("password"), vk: field("hashes"),
        device_id: field("device_id"), vk_js_token: field("token"),
        workers: v["workers"].as_u64().unwrap_or(30).clamp(3,54) as usize,
        vk_hash_mode: "auto_js".into(),
        vk_auth_mode: "auto_js".into(), captcha_mode: "wv".into(),
        tun_uds: "wintun".into(), ..ClientConfig::default()
    };
    #[cfg(windows)] {
        let dll = std::env::current_exe()?.with_file_name("wintun.dll");
        csqtt_core::tun_win::set_dll_path_override(dll.to_string_lossy().into_owned());
    }
    // The core already writes protocol events to stdout and diagnostics to stderr.
    // An embedded callback here would duplicate both (including CAPTCHA_SOLVE).
    set_events_enabled(true);
    let cancel = CancellationToken::new();
    let stdin_cancel = cancel.clone();
    // Closing the GUI also closes the pipe and cancels the tunnel.
    std::thread::spawn(move || {
        for line in io::stdin().lock().lines() {
            let Ok(line) = line else { break };
            if line == "STOP" { break; }
            csqtt_core::submit_control_line(line);
        }
        stdin_cancel.cancel();
    });
    let result = rt.block_on(csqtt_core::run_client(config, Some(cancel)));
    // Includes failures before the core's ordinary shutdown path.
    #[cfg(windows)] if result.is_err() { csqtt_core::tun_win::teardown(); }
    rt.shutdown_timeout(std::time::Duration::from_secs(3));
    csqtt_core::shutdown_process_logging();
    if let Err(error) = result {
        println!("__CSQTT_EVENT__|ERROR|{}", serde_json::json!({
            "code": "startup_failed", "message": format!("{error:#}"), "fatal": true
        }));
        std::process::exit(1);
    }
    Ok(())
}
