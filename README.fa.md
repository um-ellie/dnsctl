<div align="center">

<img src="assets/banner.svg" alt="dnsctl — Personal DNS for Linux, under your control" width="100%">

<br>

[![Platform](https://img.shields.io/badge/platform-Linux-0b1a33?style=flat-square)](docs/linux.fa.md)
[![Version](https://img.shields.io/badge/version-v1.0.2-0e7490?style=flat-square)](docs/linux.fa.md)
[![Dependencies](https://img.shields.io/badge/dependencies-none-059669?style=flat-square)](#پیش‌نیازها)
[![License](https://img.shields.io/badge/license-MIT-334155?style=flat-square)](LICENSE)

[English](README.md) · **فارسی**

</div>

<div dir="rtl">

`dnsctl` ابزاری کوچک و شفاف برای جابه‌جایی سرورهای DNS شخصی شما در لینوکس است. تنظیمات شما در پوشه Home ذخیره می‌شود، هیچ فایل ماندگاری در `/etc` ساخته نمی‌شود و هر تغییر راستی‌آزمایی می‌شود؛ اگر چیزی درست پیش نرود، همه‌چیز به‌صورت خودکار به وضعیت قبلی برمی‌گردد.

<div align="center">
<img src="assets/demo.gif" alt="نمایش ترمینال dnsctl: set، on، status، off" width="820">
</div>

## نصب

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install | bash
```

ترجیح می‌دهید اول بخوانید، بعد اجرا کنید؟ نصب‌کننده را دانلود و بررسی کنید:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install -o install
less install
bash install
```

نصب از مخزن محلی:

```bash
./install
```

## استفاده

```bash
dns set 1.1.1.1        # save your DNS servers
dns on                 # enable them
dns status             # see what is active right now
dns off                # restore your original DNS
```

کل روند کار همین است. چند دستور اضافه برای وقتی به آن‌ها نیاز دارید:

| دستور | کاربرد |
| --- | --- |
| `dns set work cloudflare` | ذخیره پروفایل نام‌دار از یک پیش‌تنظیم |
| `dns on work` | فعال‌کردن یک پروفایل نام‌دار |
| `dns profiles` | نمایش پروفایل‌های ذخیره‌شده |
| `dns presets` | پیش‌تنظیم‌های داخلی: `cloudflare`، `google`، `quad9` |
| `dns status --fast` | وضعیت بدون تست lookup |
| `dns recover` | بازگردانی وضعیت قبلی پس از crash یا `kill -9` |
| `dns uninstall` | حذف کامل و راستی‌آزمایی نبود هیچ باقی‌مانده‌ای |
| `dns --version` | نمایش نسخه نصب‌شده |

همه زیردستورها از `-h` / `--help` پشتیبانی می‌کنند.

## چرا dnsctl

- **ذخیره‌سازی در Home.** تنظیمات شما در `~/.config/dns/config` با مجوز `0600` است؛ بدون فایل ماندگار در `/etc`، بدون پردازش پس‌زمینه و بدون ویرایش فایل‌های راه‌اندازی پوسته.
- **تغییر راستی‌آزمایی‌شده.** پیش از جابه‌جایی، وضعیت قبلی در ژورنال ثبت می‌شود و پس از آن، هم پاسخ سرورها و هم resolution مؤثر سیستم بررسی می‌شود. هر خطایی یعنی بازگشت دقیق به همان وضعیت قبلی.
- **ایمن در برابر crash.** اگر فرایند وسط تغییر کشته شود، `dns recover` وضعیت ثبت‌شده را بازمی‌گرداند و `dns off` همیشه کار می‌کند، حتی با override خراب.
- **وضعیت صادقانه.** دستور `dns status` سرورهای زنده و مدیر فعال را نشان می‌دهد و اگر چیزی پشت سر شما DNS را عوض کرده باشد، هشدار می‌دهد.
- **سازگار با سیستم شما.** هر سه مدیر NetworkManager و openresolv و systemd-resolved پشتیبانی و به‌صورت خودکار تشخیص داده می‌شوند.
- **بدون وابستگی شخص ثالث.** فقط Bash و ابزارهای استاندارد لینوکس.

## پیش‌نیازها

لینوکس با Bash نسخه ۴ به بالا، `flock`، `timeout` و `getent` و برای تغییر DNS سیستم، `sudo`. ابزار `curl` فقط برای نصب و حذف از راه دور لازم است. یکی از مدیران DNS هم باید حاضر باشد: NetworkManager یا openresolv یا systemd-resolved.

در شبکه‌های خصوصی یا آفلاین که `example.com` حل نمی‌شود، به `dns on` / `dns set` گزینه `--no-verify` بدهید یا `DNS_TEST_DOMAIN` را روی دامنه‌ای بگذارید که حل می‌شود.

## حذف برنامه

```bash
dns uninstall            # add --dry-run to preview first
```

این دستور override فعال را بازمی‌گرداند، دستور نصب‌شده و تنظیمات ذخیره‌شده را حذف می‌کند و راستی‌آزمایی می‌کند که چیزی باقی نمانده باشد. حتی اگر `~/.local/bin/dns` از قبل پاک شده باشد هم کار می‌کند:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/uninstall | bash
```

## نکته امنیتی

دستور `dns` در پوشه Home شما (`~/.local/bin/dns`) نصب می‌شود و برای تغییر DNS سیستم، خودش را با `sudo` اجرا می‌کند. یعنی هر برنامه‌ای که با دسترسی کاربر شما اجرا شود می‌تواند آن را تغییر دهد و در اجرای بعدی دسترسی root بگیرد. **هرگز به این اسکریپت دسترسی sudo بدون رمز (NOPASSWD) ندهید.** جداکردن یک helper کوچک متعلق به root کار آینده است؛ جزئیات کامل این محدودیت در [راهنمای کامل](docs/linux.fa.md) آمده است.

## مستندات

- [راهنمای کامل لینوکس](docs/linux.fa.md) — همه فایل‌های لمس‌شده، قوانین دسترسی، کدهای خروج و بازگردانی دستی
- [Detailed Linux guide](docs/linux.md) — English version

## مجوز

[MIT](LICENSE)

</div>
