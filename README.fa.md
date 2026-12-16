[English](README.md) | **فارسی**

<div dir="rtl">

# dnsctl

ابزار خط فرمان سبک و امن برای تغییر DNS کل سیستم در لینوکس و ویندوز ۱۱، همراه با تست خودکار اتصال و بازگشت دقیق (Rollback) به تنظیمات قبلی.

</div>

![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%2011-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

<div dir="rtl">

## ویژگی‌های کلیدی

- **امن در حالت پیش‌فرض**: پس از هر تغییر، صحت پاسخ‌دهی DNS را بررسی می‌کند و در صورت خطا یا قطع شدن با سیگنال (`SIGINT`/`SIGTERM`/`SIGHUP` در لینوکس)، به‌صورت خودکار به وضعیت دقیق قبلی برمی‌گردد.
- **بدون نیاز به ابزار جانبی**: در لینوکس از Bash و ابزارهای بومی (`openresolv`، `NetworkManager` یا `systemd-resolved`) و در ویندوز ۱۱ از ماژول داخلی PowerShell (`DnsClient`) استفاده می‌کند.
- **بازگردانی دقیق**: وضعیت قبلی `openresolv` / NetworkManager / `systemd-resolved` در لینوکس و تنظیمات مجزای IPv4/IPv6 (اعم از DHCP یا Static) در ویندوز ۱۱ را دقیقاً برمی‌گرداند.
- **پشتیبانی از Preset و IP دلخواه**: پشتیبانی از IPv4، IPv6 (شامل IPv4-mapped IPv6) و پیش‌تنظیم‌های آماده (`cloudflare`، `google`، `quad9`).
- **ایمن در اجرای هم‌زمان**: استفاده از `flock` در لینوکس و `Mutex` سراسری در ویندوز برای جلوگیری از تداخل دستورات هم‌زمان.

## پیش‌نیازها

- **لینوکس**: `bash`، `flock`، `timeout`، `getent`، `sudo` (برای اجرای دستورات تغییردهنده بدون دسترسی root) و یکی از مدیرهای `openresolv` (`resolvconf`)، `NetworkManager` (`nmcli`) یا `systemd-resolved` (`resolvectl`).
- **ویندوز ۱۱**: PowerShell 5.1 یا بالاتر همراه با ماژول‌های داخلی `DnsClient`، `NetAdapter` و `NetTCPIP` و دسترسی Administrator (در صورت نیاز پنجره UAC نمایش داده می‌شود).

## نصب سریع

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

**نصب از روی مخزن محلی**:
- لینوکس: `./linux/install.sh`
- ویندوز ۱۱: `powershell -ExecutionPolicy Bypass -File windows\install.ps1`

## استفاده پایه

</div>

```bash
dnsctl presets       # view built-in presets and their IP addresses
dns-set cloudflare   # save DNS servers (applies immediately if already active)
dns-on               # enable saved custom DNS (defaults to cloudflare)
dns-status           # show state, active servers, manager, and lookup status
dns-off              # disable custom DNS and restore original system DNS
```

<div dir="rtl">

برای شبکه‌های آفلاین یا خصوصی می‌توانید متغیر `DNSCTL_TEST_DOMAIN` را تنظیم کنید یا از فلگ `--no-verify` در `dns-on` و `dns-set` استفاده کنید. همه دستورات از طریق `dnsctl <on|off|set|status|presets>` نیز در دسترس هستند و از `-h` / `--help` پشتیبانی می‌کنند.

## حذف برنامه

ابتدا DNS اصلی سیستم را برمی‌گرداند و سپس فایل‌های نصب‌شده را پاک می‌کند:

- **لینوکس**: `./linux/uninstall.sh`
- **ویندوز ۱۱**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

## مستندات کامل

پیش از اجرای برنامه، برای مشاهده فهرست دقیق تمام فایل‌ها، تغییرات سیستم‌عامل، نیازمندی‌های دسترسی، ماندگاری پس از ریبوت و راهنمای عیب‌یابی به مستندات زیر مراجعه کنید:

- [راهنمای کامل لینوکس](docs/linux.fa.md) ([English](docs/linux.md))
- [راهنمای کامل ویندوز ۱۱](docs/windows.fa.md) ([English](docs/windows.md))

## مجوز (License)

تحت مجوز [MIT License](LICENSE) منتشر شده است.

</div>
