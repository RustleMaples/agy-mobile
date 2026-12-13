mod acp;
mod chroot;
mod mcp_apps;
mod plugins;
mod server;
mod types;
mod workspace;

use std::net::SocketAddr;
use tracing::info;

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            std::env::var("RUST_LOG").unwrap_or_else(|_| "agy_core=info".to_string()),
        )
        .init();

    let port: u16 = std::env::var("AGY_CORE_PORT")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(18421);

    let state = server::AppState::new();
    let boot_state = state.clone();
    tokio::spawn(async move {
        let rf = boot_state.rootfs.lock().await.clone();
        let ws = boot_state.workspace.lock().await.clone();
        let st = chroot::probe_status(&rf, &ws, None).await;
        if st.root_available && st.rootfs_installed && st.agy_installed {
            let _ = server::ensure_live_session(&boot_state).await;
        }
    });
    let app = server::build_router(state);
    let addr = SocketAddr::from(([127, 0, 0, 1], port));
    info!("agy-core listening on http://{addr}");

    let listener = tokio::net::TcpListener::bind(addr).await?;
    axum::serve(listener, app).await?;
    Ok(())
}
