#!/usr/bin/env bash
#
# go-systemd-deploy
# Build a Go application and install/update its systemd service.
#
# Edit only the CONFIGURATION section for each application.
#

set -Eeuo pipefail

# ============================================================
# CONFIGURATION - EDIT THESE VALUES
# ============================================================

APP_NAME="My Go Application"          # Friendly name shown by systemd
APP_DIR="/path/to/go/project"         # Absolute path to the Go module/project
GO_BUILD_TARGET="."                   # Usually "."; e.g. "./cmd/server"
BINARY_NAME="my-go-app"               # Output executable name
SERVICE_NAME="my-go-app"              # systemd service name (without .service)
SERVICE_USER="myapp"                  # Existing Linux account that runs the app

# ============================================================
# DEPLOYMENT - NO ROUTINE EDITS NEEDED BELOW THIS LINE
# ============================================================

SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
BINARY_PATH="${APP_DIR}/${BINARY_NAME}"
BACKUP_PATH="${BINARY_PATH}.previous"
BUILD_TMP=""
UNIT_TMP=""

cleanup() {
    [[ -n "${BUILD_TMP}" && -f "${BUILD_TMP}" ]] && rm -f -- "${BUILD_TMP}"
    [[ -n "${UNIT_TMP}" && -f "${UNIT_TMP}" ]] && rm -f -- "${UNIT_TMP}"
}
trap cleanup EXIT

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

echo
echo "============================================================"
echo " Deploying: ${APP_NAME}"
echo "============================================================"

# Pre-flight checks
command -v go >/dev/null 2>&1 || fail "Go is not installed or not in PATH."
command -v systemctl >/dev/null 2>&1 || fail "systemctl is not available."
[[ -d "${APP_DIR}" ]] || fail "Application directory does not exist: ${APP_DIR}"
[[ -f "${APP_DIR}/go.mod" ]] || echo "WARNING: go.mod not found; continuing with the configured build target."
id "${SERVICE_USER}" >/dev/null 2>&1 || fail "Linux service user does not exist: ${SERVICE_USER}"
[[ -n "${SERVICE_NAME}" && "${SERVICE_NAME}" != *"/"* ]] || fail "SERVICE_NAME must be a simple service name."
[[ -n "${BINARY_NAME}" && "${BINARY_NAME}" != */* ]] || fail "BINARY_NAME must be a filename, not a path."

sudo -v

# Step 1: Build into a temporary file so a failed build does not replace
# the currently running executable.
echo
echo "[1/6] Building Go application..."
cd "${APP_DIR}"
BUILD_TMP="$(mktemp "${APP_DIR}/.${BINARY_NAME}.build.XXXXXX")"
go build -o "${BUILD_TMP}" "${GO_BUILD_TARGET}"
chmod 0755 "${BUILD_TMP}"
echo "Build successful."

# Step 2: Prepare the systemd unit file.
echo
echo "[2/6] Creating/updating systemd service..."
UNIT_TMP="$(mktemp)"
cat > "${UNIT_TMP}" <<EOF
[Unit]
Description=${APP_NAME}
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=${SERVICE_USER}
WorkingDirectory=${APP_DIR}
ExecStart=${BINARY_PATH}
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# Preserve the previous executable for rollback.
HAD_OLD_BINARY="false"
if [[ -f "${BINARY_PATH}" ]]; then
    cp -p -- "${BINARY_PATH}" "${BACKUP_PATH}"
    HAD_OLD_BINARY="true"
fi

# Install the new executable and service definition.
install -m 0755 "${BUILD_TMP}" "${BINARY_PATH}.new"
mv -f -- "${BINARY_PATH}.new" "${BINARY_PATH}"
sudo install -m 0644 "${UNIT_TMP}" "${SERVICE_FILE}"

# Step 3: Reload systemd configuration.
echo
echo "[3/6] Reloading systemd..."
sudo systemctl daemon-reload

# Step 4: Enable service at boot.
echo
echo "[4/6] Enabling service..."
sudo systemctl enable "${SERVICE_NAME}"

# Step 5: Restart the application.
echo
echo "[5/6] Restarting service..."
RESTART_OK="true"
if ! sudo systemctl restart "${SERVICE_NAME}"; then
    RESTART_OK="false"
fi

sleep 2

# Step 6: Verify service; restore the previous binary if startup failed.
echo
echo "[6/6] Verifying service..."
if [[ "${RESTART_OK}" == "true" ]] && sudo systemctl is-active --quiet "${SERVICE_NAME}"; then
    echo
    echo "============================================================"
    echo " DEPLOYMENT SUCCESSFUL"
    echo "============================================================"
    echo "Application : ${APP_NAME}"
    echo "Binary      : ${BINARY_PATH}"
    echo "Service     : ${SERVICE_NAME}.service"
    echo "Run as      : ${SERVICE_USER}"
    echo
    sudo systemctl status "${SERVICE_NAME}" --no-pager
    echo
    echo "Previous binary backup (if one existed): ${BACKUP_PATH}"
else
    echo
    echo "DEPLOYMENT FAILED: service did not become active."

    if [[ "${HAD_OLD_BINARY}" == "true" && -f "${BACKUP_PATH}" ]]; then
        echo "Restoring previous executable..."
        cp -p -- "${BACKUP_PATH}" "${BINARY_PATH}"
        sudo systemctl restart "${SERVICE_NAME}" || true
    else
        echo "No previous executable was available to restore."
    fi

    echo
    sudo journalctl -u "${SERVICE_NAME}" -n 40 --no-pager || true
    exit 1
fi
