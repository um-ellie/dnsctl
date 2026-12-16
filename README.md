# dnsctl

**A small, safe command-line tool to switch your system DNS on Linux and Windows 11.**

**ابزار کوچک و امن خط فرمان برای تغییر DNS سیستم در لینوکس و ویندوز ۱۱.**

[English](#english) | [فارسی](#فارسی)

---

<a id="english"></a>

## English

Switch to a custom DNS with one command and go back just as easily. If the new servers fail a test lookup, `dnsctl` rolls back automatically to your exact prior DNS state.

### Install (One `curl` Link — Auto-Detects OS)

**Linux** (or Git Bash on Windows):
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**Windows 11 (Command Prompt)**:
```cmd
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"
```

**Windows 11 (PowerShell)**:
```powershell
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "$env:TEMP\dnsctl-install.cmd"; & "$env:TEMP\dnsctl-install.cmd"
```

**From a local clone**:
- Linux: `sudo ./linux/install.sh`
- Windows 11: `powershell -ExecutionPolicy Bypass -File windows\install.ps1`

### Uninstall

Restores your original DNS first, then removes installed files:
- **Linux**: `sudo ./linux/uninstall.sh`
- **Windows 11**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

### Quick start

```bash
dns-set cloudflare   # choose servers
dns-on               # activate them
dns-status           # check that it works
dns-off              # restore your original DNS
```

### Commands

| Command | Description |
| --- | --- |
| `dns-set <preset or IPs>` | Save DNS servers. If custom DNS is already active, they are applied right away. |
| `dns-on` | Activate the saved servers (defaults to `cloudflare` if none are saved). |
| `dns-off` | Remove the custom DNS and restore the original one (DHCP or previous static on Windows 11). |
| `dns-status` | Show the state, active servers, DNS manager and a test lookup. Works without admin/root. |

Every command accepts `-h` or `--help`. The same commands are also available as `dnsctl on|off|set|status`.

### Presets

| Name | Servers |
| --- | --- |
| `cloudflare` | `1.1.1.1` `1.0.0.1` |
| `google` | `8.8.8.8` `8.8.4.4` |
| `quad9` | `9.9.9.9` `149.112.112.112` |

### Project Layout

- `install` — Unified OS-detecting `curl` entry point.
- `linux/` — Linux implementation (`openresolv` & `NetworkManager`, temporary per-session changes).
- `windows/` — Windows 11 implementation (built-in PowerShell `DnsClient`, active default-route adapter, exact DHCP/static restore).

### Tests

Both test suites run in isolated mock environments and never modify your real system DNS:

```bash
# Linux
bash linux/tests/test_dnsctl.sh
```

```powershell
# Windows 11
powershell -NoProfile -ExecutionPolicy Bypass -File windows\tests\test_dnsctl.ps1
```

---

<a id="فارسی"></a>

<div dir="rtl">

## فارسی

با یک دستور به DNS دلخواه خود تغییر دهید و با یک دستور به حالت دقیق قبلی برگردید. اگر سرورهای جدید در تست جست‌وجو (lookup) شکست بخورند، `dnsctl` خودکار به وضعیت قبلی برمی‌گردد.

### نصب (یک لینک `curl` واحد با تشخیص خودکار سیستم‌عامل)

**لینوکس** (یا Git Bash در ویندوز):

</div>

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

<div dir="rtl">

**ویندوز ۱۱ (Command Prompt)**:

</div>

```cmd
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"
```

<div dir="rtl">

**ویندوز ۱۱ (PowerShell)**:

</div>

```powershell
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "$env:TEMP\dnsctl-install.cmd"; & "$env:TEMP\dnsctl-install.cmd"
```

<div dir="rtl">

### حذف

ابتدا DNS اصلی شما را برمی‌گرداند و سپس فایل‌های نصب‌شده را پاک می‌کند:
- **لینوکس**: `sudo ./linux/uninstall.sh`
- **ویندوز ۱۱**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

### شروع سریع

</div>

```bash
dns-set cloudflare   # انتخاب سرورها
dns-on               # فعال‌سازی
dns-status           # بررسی وضعیت و تست اتصال
dns-off              # بازگشت به DNS اصلی
```

<div dir="rtl">

### دستورها

| دستور | توضیح |
| --- | --- |
| `dns-set <preset یا IP>` | سرورهای DNS را ذخیره می‌کند. اگر از قبل فعال باشد، بلافاصله اعمال می‌شود. |
| `dns-on` | سرورهای ذخیره‌شده را فعال می‌کند (اگر چیزی ذخیره نشده باشد، `cloudflare` به‌کار می‌رود). |
| `dns-off` | DNS سفارشی را برمی‌دارد و وضعیت اصلی (از جمله DHCP یا Static قبلی در ویندوز ۱۱) را برمی‌گرداند. |
| `dns-status` | وضعیت، سرورهای فعال، مدیر DNS و نتیجه تست جست‌وجو را نشان می‌دهد. بدون Admin/root کار می‌کند. |

### تست‌ها

هر دو مجموعه تست در محیط ایزوله اجرا می‌شوند و هرگز به DNS واقعی سیستم دست نمی‌زنند:

</div>

```bash
# لینوکس
bash linux/tests/test_dnsctl.sh
```

```powershell
# ویندوز ۱۱
powershell -NoProfile -ExecutionPolicy Bypass -File windows\tests\test_dnsctl.ps1
```
