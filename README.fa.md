<div dir="rtl">

[English](README.md) | **فارسی**

# dnsctl

ابزاری مینیمال و بدون وابستگی خارجی برای تغییر DNS کل سیستم در لینوکس همراه با راستی‌آزمایی خودکار و بازگشت دقیق به تنظیمات قبلی.

![Platform](https://img.shields.io/badge/platform-Linux-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## ویژگی‌های کلیدی

- **ایمن به‌صورت پیش‌فرض**: پس از هر تغییر، عملکرد DNS را از طریق resolver سیستم بررسی می‌کند و در صورت خطا یا دریافت سیگنال قطع (`SIGINT`/`SIGTERM`/`SIGHUP`) به‌طور خودکار به DNS قبلی بازمی‌گردد.
- **بدون وابستگی خارجی**: فقط از Bash و ابزارهای بومی لینوکس (`openresolv`، `NetworkManager` یا `systemd-resolved`) استفاده می‌کند.
- **بازگردانی دقیق**: هنگام غیرفعال‌سازی یا بازگشت خودکار، وضعیت قبلی `openresolv`، `NetworkManager` یا `systemd-resolved` را دقیقاً بازمی‌گرداند.
- **پشتیبانی از IP دلخواه و پیش‌تنظیم‌ها**: از IPv4، IPv6 (از جمله IPv4-mapped IPv6) و پیش‌تنظیم‌های آماده (`cloudflare`، `google`، `quad9`) پشتیبانی می‌کند.
- **ایمن در برابر اجرای هم‌زمان**: برای جلوگیری از تغییرات تداخلی از `flock` روی `/run/dnsctl.lock` استفاده می‌کند.

## پیش‌نیازها

- **فقط لینوکس**: Bash نسخه ۴ به بالا، `flock`، `timeout`، `getent`، `sudo` (برای تغییرات بدون دسترسی root) و یکی از مدیران `openresolv` (`resolvconf`)، `NetworkManager` (`nmcli`) یا `systemd-resolved` (`resolvectl`).

## نصب سریع

**نصب از راه دور**:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**نصب از مخزن محلی**:

```bash
./linux/install.sh
```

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

```bash
./linux/uninstall.sh
```

## مستندات کامل

پیش از اجرای `dnsctl`، جزئیات فنی کامل شامل تمام فایل‌های لمس‌شده، تغییرات سیستم‌عامل، سطح دسترسی لازم، ماندگاری پس از ریبوت و عیب‌یابی را مطالعه کنید:

- [راهنمای کامل لینوکس](docs/linux.fa.md) ([Linux Detailed Guide](docs/linux.md))

## مجوز

منتشرشده تحت [مجوز MIT](LICENSE).

</div>
