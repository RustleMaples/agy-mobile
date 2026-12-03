use crate::types::{CoreEvent, EnvStatus};
use anyhow::{bail, Context, Result};
use std::sync::{Mutex, OnceLock};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::process::Command;
use tokio::sync::broadcast;

pub const DEFAULT_ROOTFS: &str = "/data/local/agy-rootfs";
pub const DEFAULT_WORKSPACE: &str = "/sdcard";
pub const DEFAULT_ROOTFS_URL: &str =
    "https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.5-base-arm64.tar.gz";

static MOUNTED_ROOTFS: OnceLock<Mutex<Option<String>>> = OnceLock::new();
static AGY_VERSION_CACHE: OnceLock<Mutex<Option<String>>> = OnceLock::new();
static VERSION_PROBING: OnceLock<Mutex<bool>> = OnceLock::new();

fn mounted_cache() -> &'static Mutex<Option<String>> {
    MOUNTED_ROOTFS.get_or_init(|| Mutex::new(None))
}

fn version_cache() -> &'static Mutex<Option<String>> {
    AGY_VERSION_CACHE.get_or_init(|| Mutex::new(None))
}

fn version_probing_flag() -> &'static Mutex<bool> {
    VERSION_PROBING.get_or_init(|| Mutex::new(false))
}

pub fn invalidate_mount_cache() {
    if let Ok(mut guard) = mounted_cache().lock() {
        *guard = None;
    }
}

/// Run a shell command with Android root (`su -M -c ...`) so mount namespaces are global.
pub async fn run_su(cmd: &str) -> Result<(bool, String)> {
    let output = Command::new("su")
        .args(["-M", "-c", cmd])
        .output()
        .await
        .context("failed to execute su -M")?;
    let mut text = String::from_utf8_lossy(&output.stdout).to_string();
    let stderr = String::from_utf8_lossy(&output.stderr);
    if !stderr.is_empty() {
        if !text.is_empty() && !text.ends_with('\n') {
            text.push('\n');
        }
        text.push_str(&stderr);
    }
    Ok((output.status.success(), text.trim().to_string()))
}

/// Inspect root, rootfs, chroot mount state, and agy binary inside chroot in ONE su call.
pub async fn probe_status(
    rootfs: &str,
    workspace: &str,
    session_id: Option<String>,
) -> EnvStatus {
    let check_cmd = format!(
        r#"
        echo "UID=$(id)"
        ROOTFS="{rootfs}"
        [ -x "$ROOTFS/bin/sh" ] && echo "ROOTFS=1" || echo "ROOTFS=0"
        grep -q " $ROOTFS/proc " /proc/mounts 2>/dev/null && echo "MOUNTED=1" || echo "MOUNTED=0"
        if [ -x "$ROOTFS/root/.local/bin/agy" ] || [ -x "$ROOTFS/usr/local/bin/agy" ]; then
          echo "AGY=1"
        else
          echo "AGY=0"
        fi
        "#
    );

    let (cmd_ok, probe_out) = match run_su(&check_cmd).await {
        Ok((ok, out)) => (ok, out),
        Err(e) => {
            return EnvStatus {
                root_available: false,
                root_id: e.to_string(),
                rootfs_path: rootfs.to_string(),
                rootfs_installed: false,
                chroot_mounted: false,
                agy_installed: false,
                agy_version: String::new(),
                session_active: session_id.is_some(),
                session_id,
                workspace: workspace.to_string(),
            };
        }
    };

    let root_id = probe_out
        .lines()
        .find_map(|l| l.strip_prefix("UID="))
        .unwrap_or(probe_out.trim())
        .to_string();
    let root_available = cmd_ok && root_id.contains("uid=0");

    if !root_available {
        return EnvStatus {
            root_available: false,
            root_id,
            rootfs_path: rootfs.to_string(),
            rootfs_installed: false,
            chroot_mounted: false,
            agy_installed: false,
            agy_version: String::new(),
            session_active: session_id.is_some(),
            session_id,
            workspace: workspace.to_string(),
        };
    }

    let rootfs_installed = probe_out.contains("ROOTFS=1");
    let chroot_mounted = probe_out.contains("MOUNTED=1");
    let agy_installed = probe_out.contains("AGY=1");

    if chroot_mounted {
        if let Ok(mut guard) = mounted_cache().lock() {
            *guard = Some(rootfs.to_string());
        }
    }

    let cached_ver = version_cache()
        .lock()
        .ok()
        .and_then(|g| g.clone());

    let agy_version = if let Some(ver) = cached_ver {
        ver
    } else if rootfs_installed && chroot_mounted && agy_installed {
        let should_spawn = version_probing_flag()
            .lock()
            .map(|mut flag| {
                if *flag {
                    false
                } else {
                    *flag = true;
                    true
                }
            })
            .unwrap_or(false);
        if should_spawn {
            let rf = rootfs.to_string();
            tokio::spawn(async move {
                let ver_cmd = chroot_shell_cmd(&rf, "agy --version 2>&1 | head -n 1");
                if let Ok((_, s)) = run_su(&ver_cmd).await {
                    let clean = s.trim().to_string();
                    if !clean.is_empty() {
                        if let Ok(mut vc) = version_cache().lock() {
                            *vc = Some(clean);
                        }
                    }
                }
                if let Ok(mut flag) = version_probing_flag().lock() {
                    *flag = false;
                }
            });
        }
        "ready".to_string()
    } else {
        String::new()
    };

    EnvStatus {
        root_available: true,
        root_id,
        rootfs_path: rootfs.to_string(),
        rootfs_installed,
        chroot_mounted,
        agy_installed,
        agy_version,
        session_active: session_id.is_some(),
        session_id,
        workspace: workspace.to_string(),
    }
}

/// Build a `chroot` shell command with clean Linux env inheriting Android's system timezone.
pub fn chroot_shell_cmd(rootfs: &str, inner_cmd: &str) -> String {
    let escaped = inner_cmd.replace('\'', "'\\''");
    format!(
        "SYS_TZ=\"$(getprop persist.sys.timezone 2>/dev/null)\"; \
         [ -z \"$SYS_TZ\" ] && SYS_TZ=UTC; \
         chroot \"{rootfs}\" /usr/bin/env -i \
         HOME=/root \
         USER=root \
         LANG=C.UTF-8 \
         TZ=\"$SYS_TZ\" \
         TERM=xterm-256color \
         PATH=/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
         /bin/sh -c '{escaped}'"
    )
}

/// Ensure `/proc`, `/sys`, `/dev`, `/dev/pts`, `/sdcard`, and attachment dir are mounted/prepared in chroot.
pub async fn ensure_mounted(rootfs: &str) -> Result<()> {
    if let Ok(guard) = mounted_cache().lock() {
        if guard.as_deref() == Some(rootfs) {
            return Ok(());
        }
    }

    let script = format!(
        r#"
        set -e
        ROOTFS="{rootfs}"
        mkdir -p "$ROOTFS/proc" "$ROOTFS/sys" "$ROOTFS/dev" "$ROOTFS/dev/pts" "$ROOTFS/dev/shm" "$ROOTFS/sdcard" "$ROOTFS/tmp" "$ROOTFS/tmp/agy-attachments" "$ROOTFS/etc"
        chmod 1777 "$ROOTFS/tmp" "$ROOTFS/tmp/agy-attachments" "$ROOTFS/dev/shm" 2>/dev/null || true

        is_mnt() {{ grep -q " $1 " /proc/mounts 2>/dev/null; }}

        is_mnt "$ROOTFS/proc" || mount -t proc proc "$ROOTFS/proc"
        is_mnt "$ROOTFS/sys" || mount -t sysfs sysfs "$ROOTFS/sys"
        is_mnt "$ROOTFS/dev" || mount --bind /dev "$ROOTFS/dev"
        is_mnt "$ROOTFS/dev/pts" || mount -t devpts devpts "$ROOTFS/dev/pts"
        if [ -d /storage/emulated/0 ]; then
          is_mnt "$ROOTFS/sdcard" || mount --bind /storage/emulated/0 "$ROOTFS/sdcard"
        fi

        # Ensure DNS works inside chroot (Android doesn't use /etc/resolv.conf)
        printf "nameserver 8.8.8.8\nnameserver 1.1.1.1\n" > "$ROOTFS/etc/resolv.conf"

        # Sync Android system timezone into chroot
        SYS_TZ="$(getprop persist.sys.timezone 2>/dev/null || true)"
        if [ -n "$SYS_TZ" ]; then
          printf "%s\n" "$SYS_TZ" > "$ROOTFS/etc/timezone"
          if [ -f "$ROOTFS/usr/share/zoneinfo/$SYS_TZ" ]; then
            ln -sf "/usr/share/zoneinfo/$SYS_TZ" "$ROOTFS/etc/localtime"
          fi
        fi
        "#
    );
    let (ok, out) = run_su(&script).await?;
    if !ok {
        bail!("failed to mount chroot: {out}");
    }
    if let Ok(mut guard) = mounted_cache().lock() {
        *guard = Some(rootfs.to_string());
    }
    Ok(())
}

/// Download and extract an ARM64 Linux rootfs into `rootfs`, streaming log lines to `tx`.
pub async fn bootstrap_rootfs(
    rootfs: &str,
    tarball_url: Option<&str>,
    tx: &broadcast::Sender<CoreEvent>,
) -> Result<()> {
    invalidate_mount_cache();
    let url = tarball_url
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(DEFAULT_ROOTFS_URL);
    let script = format!(
        r#"
        set -e
        ROOTFS="{rootfs}"
        TAR="/data/local/tmp/agy-rootfs.tar.gz"
        echo "[1/4] Preparing $ROOTFS ..."
        mkdir -p "$ROOTFS" /data/local/tmp
        echo "[2/4] Downloading ARM64 rootfs from {url} ..."
        if command -v curl >/dev/null 2>&1; then
          curl -fSL "{url}" -o "$TAR"
        elif command -v wget >/dev/null 2>&1; then
          wget -O "$TAR" "{url}"
        else
          echo "ERROR: neither curl nor wget found on Android host" >&2
          exit 1
        fi
        echo "[3/4] Extracting rootfs (gzip, Toybox native) ..."
        tar -xzf "$TAR" -C "$ROOTFS"
        rm -f "$TAR"
        echo "[4/4] Configuring DNS & mounts ..."
        mkdir -p "$ROOTFS/etc"
        printf "nameserver 8.8.8.8\nnameserver 1.1.1.1\n" > "$ROOTFS/etc/resolv.conf"
        echo "Rootfs ready at $ROOTFS"
        "#
    );

    stream_su_command(&script, tx).await?;
    ensure_mounted(rootfs).await?;
    let _ = tx.send(CoreEvent::SetupLog {
        line: "Chroot mounted successfully (including /dev & /sdcard).".to_string(),
    });
    Ok(())
}

/// Execute an arbitrary command inside chroot and stream its stdout/stderr lines.
pub async fn exec_in_chroot_stream(
    rootfs: &str,
    cmd: &str,
    tx: &broadcast::Sender<CoreEvent>,
) -> Result<()> {
    ensure_mounted(rootfs).await?;
    let wrapped = chroot_shell_cmd(rootfs, cmd);
    stream_su_command(&wrapped, tx).await
}

async fn stream_su_command(cmd: &str, tx: &broadcast::Sender<CoreEvent>) -> Result<()> {
    let mut child = Command::new("su")
        .args(["-M", "-c", cmd])
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .spawn()
        .context("failed to spawn su -M")?;

    let stdout = child.stdout.take();
    let stderr = child.stderr.take();

    let tx_out = tx.clone();
    let out_task = tokio::spawn(async move {
        if let Some(out) = stdout {
            let mut lines = BufReader::new(out).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let _ = tx_out.send(CoreEvent::SetupLog { line });
            }
        }
    });

    let tx_err = tx.clone();
    let err_task = tokio::spawn(async move {
        if let Some(err) = stderr {
            let mut lines = BufReader::new(err).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let _ = tx_err.send(CoreEvent::SetupLog {
                    line: format!("[stderr] {line}"),
                });
            }
        }
    });

    let status = child.wait().await?;
    let _ = out_task.await;
    let _ = err_task.await;

    if !status.success() {
        bail!("command exited with status {status}");
    }
    Ok(())
}
