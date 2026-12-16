# CLI Contract: dnsctl

## Command Responsibilities (Unchanged Core Contract)
- `dns-set [--no-verify] <server|preset> [server...]`: Validates and saves the DNS servers to configuration. If custom DNS is `off`, it **only** saves and does **not** activate. If custom DNS is already `on`, it applies the new servers and rolls back both adapter/backend and config if any step fails.
- `dns-on [--no-verify]`: Activates the saved custom DNS servers (or `cloudflare` preset if none saved).
- `dns-off`: Restores original DNS and removes active state.
- `dns-status`: Displays status, active servers, saved servers, manager/backend, and single-attempt lookup result:
  ```text
  Custom DNS : <on|off>
  Servers    : <active servers or none>
  Saved      : <saved servers or none>
  Manager    : <backend/manager or unknown>
  Lookup     : <ok|failed>
  ```
