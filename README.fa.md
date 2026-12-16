<div dir="rtl">

[English](README.md) | **فارسی**

# dnsctl

ابزاری مینیمال و بدون وابستگی خارجی برای تغییر DNS کل سیستم در لینوکس و ویندوز ۱۱ همراه با راستی‌آزمایی خودکار و بازگشت دقیق به تنظیمات قبلی.

![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%2011-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## ویژگی‌های کلیدی

- **ایمن به‌صورت پیش‌فرض**: پس از هر تغییر، عملکرد DNS را از طریق resolver سیستم بررسی می‌کند و در صورت خطا یا دریافت سیگنال قطع (`SIGINT`/`SIGTERM`/`SIGHUP` در لینوکس) به‌طور خودکار به DNS قبلی بازمی‌گردد.
- **بدون وابستگی خارجی**: در لینوکس فقط از Bash و ابزارهای بومی (`openresolv`، `NetworkManager` یا `systemd-resolved`) و در ویندوز ۱۱ از ماژول‌های داخلی PowerShell (`DnsClient`) استفاده می‌کند.
- **بازگردانی دقیق**: وضعیت قبلی `openresolv`، `NetworkManager` یا `systemd-resolved` را در لینوکس و تنظیمات DHCP یا استاتیک IPv4/IPv6 را در ویندوز ۱۱ دقیقاً بازمی‌گرداند.
- **پشتیبانی از IP دلخواه و پیش‌تنظیم‌ها**: از IPv4، IPv6 (از جمله IPv4-mapped IPv6) و پیش‌تنظیم‌های آماده (`cloudflare`، `google`، `quad9`) پشتیبانی می‌کند.
- **ایمن در برابر اجرای هم‌زمان**: از `flock` در لینوکس و `Global\dnsctl.lock` Mutex در ویندوز استفاده می‌کند.

## پیش‌نیازها

- **لینوکس**: Bash نسخه ۴ به بالا، `flock`، `timeout`، `getent`، `sudo` (برای تغییرات بدون دسترسی root) و یکی از مدیران `openresolv` (`resolvconf`)، `NetworkManager` (`nmcli`) یا `systemd-resolved` (`resolvectl`).
- **ویندوز ۱۱**: PowerShell نسخه ۵.۱ به بالا با ماژول‌های داخلی `DnsClient`، `NetAdapter` و `NetTCPIP` و دسترسی Administrator (در زمان تغییر DNS از طریق UAC درخواست می‌شود).

## نصب سریع

**لینوکس** (یا Git Bash در ویندوز):

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**ویندوز ۱۱ (Command Prompt)**:

```cmd
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"
```

**ویندوز ۱۱ (PowerShell)**:

```powershell
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "$env:TEMP\dnsctl-install.cmd"; & "$env:TEMP\dnsctl-install.cmd"
```

**نصب از مخزن محلی**:
- لینوکس: `./linux/install.sh`
- ویندوز ۱۱: `powershell -ExecutionPolicy Bypass -File windows\install.ps1`

## استفاده پایه

```bash
dnsctl presets       # list built-in presets and their IP addresses
dns-set cloudflare   # save DNS servers (updates active DNS only if already on)
dns-on               # enable saved custom DNS (defaults to cloudflare if unset)
dns-status           # show state, active servers, saved config, manager, and lookup
dns-status --fast    # show status immediately without running a lookup probe
dns-off              # disable custom DNS and restore original system DNS
```

در شبکه‌های آفلاین یا خصوصی می‌توانید `--no-verify` را به `dns-on` یا `dns-set` بدهید یا `DNSCTL_TEST_DOMAIN` را تنظیم کنید. تمام دستورها با قالب `dnsctl <on|off|set|status|presets>` و گزینه `-h` / `--help` نیز کار می‌کنند.

## حذف نصب

ابتدا DNS اصلی سیستم را بازمی‌گرداند و سپس فایل‌های نصب‌شده را پاک می‌کند:

- **لینوکس**: `./linux/uninstall.sh`
- **ویندوز ۱۱**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

## مستندات کامل

پیش از اجرای `dnsctl`، جزئیات فنی کامل شامل تمام فایل‌های لمس‌شده، تغییرات سیستم‌عامل، سطح دسترسی لازم، ماندگاری پس از ریبوت و عیب‌یابی را مطالعه کنید:

- [راهنمای کامل لینوکس](docs/linux.fa.md) ([Linux Detailed Guide](docs/linux.md))
- [راهنمای کامل ویندوز ۱۱](docs/windows.fa.md) ([Windows 11 Detailed Guide](docs/windows.md))

## مجوز

منتشرشده تحت [مجوز MIT](LICENSE).

</div>
