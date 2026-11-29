# dnsctl

**A small, safe command-line tool to switch your system DNS on Linux.**

**ابزار کوچک و امن خط فرمان برای تغییر DNS سیستم در لینوکس.**

[English](#english) | [فارسی](#فارسی)

---

<a id="english"></a>

## English

Switch to a custom DNS with one command and go back just as easily. If the new servers fail a test lookup, `dnsctl` rolls back automatically. Changes are temporary and reset on reboot.

Tested on Debian 13 (KDE) with `openresolv` and `NetworkManager`.

### Install

```bash
sudo ./install.sh
```

This installs `dnsctl`, creates the `dns-on`, `dns-off`, `dns-set` and `dns-status` commands, and initializes `/etc/dnsctl.conf`.

To remove it (restores your original DNS first):

```bash
sudo ./uninstall.sh
```

### Quick start

```bash
dns-set cloudflare   # choose servers (saved to /etc/dnsctl.conf)
dns-on               # activate them
dns-status           # check that it works
dns-off              # restore your original DNS
```

### Commands

| Command | Description |
| --- | --- |
| `dns-set <preset or IPs>` | Save DNS servers. If custom DNS is already active, they are applied right away. |
| `dns-on` | Activate the saved servers (defaults to `cloudflare` if none are saved). |
| `dns-off` | Remove the custom DNS and restore the original one. Safe to run repeatedly. |
| `dns-status` | Show the state, active servers, DNS manager and a test lookup. Works without root. |

Every command accepts `-h` or `--help`. The same commands are also available as `dnsctl on|off|set|status`.

### Presets

| Name | Servers |
| --- | --- |
| `cloudflare` | `1.1.1.1` `1.0.0.1` |
| `google` | `8.8.8.8` `8.8.4.4` |
| `quad9` | `9.9.9.9` `149.112.112.112` |

You can also pass your own IPv4 or IPv6 addresses:

```bash
dns-set 1.1.1.1 2606:4700:4700::1111
```

### Good to know

- Root is not required to type the commands. `dnsctl` asks for `sudo` when it needs it, except for `dns-status`.
- If a lookup test fails after a change, the previous DNS state is restored automatically.
- Only one `dnsctl` command can run at a time (file locking).
- Because `dns-on` and `dns-off` are plain commands, you can call them from any network or VPN hook you use.

### Tests

The test suite runs in an isolated mock-root environment and never touches your real system:

```bash
bash tests/test_dnsctl.sh
```

---

<a id="فارسی"></a>

<div dir="rtl">

## فارسی

با یک دستور به DNS دلخواه خود تغییر دهید و با یک دستور به حالت قبل برگردید. اگر سرورهای جدید در تست جست‌وجو (lookup) شکست بخورند، `dnsctl` خودکار به حالت قبل برمی‌گردد. تغییرات موقتی هستند و با راه‌اندازی مجدد سیستم از بین می‌روند.

روی Debian 13 (KDE) با `openresolv` و `NetworkManager` آزمایش شده است.

### نصب

</div>

```bash
sudo ./install.sh
```

<div dir="rtl">

این دستور برنامه `dnsctl` را نصب می‌کند، دستورهای `dns-on`، `dns-off`، `dns-set` و `dns-status` را می‌سازد و فایل `/etc/dnsctl.conf` را آماده می‌کند.

برای حذف (ابتدا DNS اصلی شما را برمی‌گرداند):

</div>

```bash
sudo ./uninstall.sh
```

<div dir="rtl">

### شروع سریع

</div>

```bash
dns-set cloudflare   # choose servers (saved to /etc/dnsctl.conf)
dns-on               # activate them
dns-status           # check that it works
dns-off              # restore your original DNS
```

<div dir="rtl">

### دستورها

| دستور | توضیح |
| --- | --- |
| `dns-set <preset یا IP>` | سرورهای DNS را ذخیره می‌کند. اگر DNS سفارشی از قبل فعال باشد، بلافاصله اعمال می‌شود. |
| `dns-on` | سرورهای ذخیره‌شده را فعال می‌کند (اگر چیزی ذخیره نشده باشد، `cloudflare` را به‌کار می‌برد). |
| `dns-off` | DNS سفارشی را حذف و DNS اصلی را برمی‌گرداند. اجرای مکرر آن بی‌خطر است. |
| `dns-status` | وضعیت، سرورهای فعال، مدیر DNS و نتیجه یک تست جست‌وجو را نشان می‌دهد. بدون root کار می‌کند. |

همه دستورها گزینه `-h` یا `--help` را می‌پذیرند. همین دستورها به‌شکل `dnsctl on|off|set|status` هم در دسترس‌اند.

### پیش‌تنظیم‌ها

| نام | سرورها |
| --- | --- |
| `cloudflare` | `1.1.1.1` ‎`1.0.0.1` |
| `google` | `8.8.8.8` ‎`8.8.4.4` |
| `quad9` | `9.9.9.9` ‎`149.112.112.112` |

می‌توانید آدرس‌های IPv4 یا IPv6 دلخواه خود را هم بدهید:

</div>

```bash
dns-set 1.1.1.1 2606:4700:4700::1111
```

<div dir="rtl">

### نکته‌ها

- برای تایپ دستورها نیازی به root نیست. `dnsctl` در صورت نیاز خودش `sudo` می‌خواهد، به‌جز `dns-status`.
- اگر بعد از تغییر، تست جست‌وجو شکست بخورد، وضعیت قبلی DNS خودکار برگردانده می‌شود.
- در هر لحظه فقط یک دستور `dnsctl` اجرا می‌شود (قفل فایل).
- چون `dns-on` و `dns-off` دستورهای ساده‌ای هستند، می‌توانید آن‌ها را از هر hook شبکه یا VPN دلخواه خود صدا بزنید.

### تست‌ها

مجموعه تست‌ها در یک محیط ایزوله اجرا می‌شود و هرگز به سیستم واقعی شما دست نمی‌زند:

</div>

```bash
bash tests/test_dnsctl.sh
```
