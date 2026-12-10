# go-systemd-deploy

A reusable Bash deployment helper for Go applications running on Linux with systemd.

It builds a Go project, creates or updates its systemd unit, reloads systemd, enables the service at boot, restarts the application, and checks whether it is active.

If a previously deployed binary exists and the new service does not start, the script restores the previous binary and attempts to restart it.

## Requirements

- Linux with systemd
- Go installed and available in `PATH`
- `sudo` privileges to install and manage systemd services
- An existing Linux account for the service (`SERVICE_USER`)
- A Go project directory accessible to the user running the deployment script

## Files

```text
go-systemd-deploy/
├── deploy.sh
├── README.md
└── .gitignore
```

## Configure

Open `deploy.sh` and edit only the configuration section near the top:

| Variable | Purpose | Example |
|---|---|---|
| `APP_NAME` | Friendly systemd description | `Game Center API` |
| `APP_DIR` | Absolute path to the Go project/module | `/opt/myapp` |
| `GO_BUILD_TARGET` | Go package to build, relative to the module | `.` or `./cmd/server` |
| `BINARY_NAME` | Name of the compiled executable | `myapp` |
| `SERVICE_NAME` | systemd service name, without `.service` | `myapp` |
| `SERVICE_USER` | Existing Linux account that runs the app | `myapp` |

The default build target is `.`, which builds the Go package in the project/module directory. For a project whose main package is under `cmd/server`, set it to `./cmd/server`.

## Deploy or redeploy

From the directory containing the script:

```bash
chmod +x deploy.sh
./deploy.sh
```

Run the same command after changing Go source code. The script rebuilds the application and restarts the same systemd service.

## Useful service commands

Replace `myapp` with your configured `SERVICE_NAME`.

```bash
sudo systemctl status myapp
sudo journalctl -u myapp -f
sudo systemctl restart myapp
sudo systemctl stop myapp
```

## Important notes

- Run the script as the deployment user, not necessarily as root; it uses `sudo` for systemd operations.
- `APP_DIR` must be writable by the deployment user because the binary is built and installed there.
- `SERVICE_USER` must already exist. Ensure it has the file and directory permissions the application needs.
- The script backs up the previous binary as `<binary>.previous` before replacing it. Keep in mind this is a simple executable rollback, not a full rollback of application data, configuration, or systemd unit changes.
- Review the generated service unit and adapt it if your application needs environment files, additional permissions, capabilities, resource limits, or other systemd settings.
- Do not commit credentials, cookies, tokens, private environment files, production data, or compiled binaries.

## License

No license is currently included. Add a license file if you later want to grant others explicit reuse rights.
