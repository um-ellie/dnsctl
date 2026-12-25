<div dir="rtl">

[English](linux.md) | **فارسی** | [بازگشت به README](../README.fa.md)

# dns — راهنمای کامل لینوکس

این مستند رفتار دقیق `dns` را در لینوکس مستقیماً بر اساس کدهای `install`، `uninstall`، `linux/install.sh`، `linux/uninstall.sh` و `linux/bin/dns` توضیح می‌دهد.

## ۱. اجزای برنامه

| بخش | نقش |
| --- | --- |
| `install` | راه‌انداز نصب مخصوص لینوکس: در صورت وجود `linux/install.sh` محلی آن را اجرا می‌کند، یا `linux/install.sh` و `linux/bin/dns` را با `curl` در پوشه موقت (`mktemp -d`) دانلود، اجرا و پاک می‌کند. سایر سیستم‌عامل‌ها را با کد `1` رد می‌کند. |
| `linux/install.sh` | فقط فایل `$DNS_BIN_DIR/dns` (`0755`، پیش‌فرض `~/.local/bin/dns`) را بدون هیچ symlink قدیمی نصب می‌کند. مسیر نصب، مسیر تنظیمات Home، یادآوری `PATH` و هشدار فایل‌های قدیمی را چاپ می‌کند و هیچ فایل shell rc یا DNS سیستم را دستکاری نمی‌کند. |
| `linux/bin/dns` | اسکریپت واحد Bash 4+ (`set -euo pipefail`) برای زیردستورهای `on`، `off`، `set`، `status`، `presets`، `uninstall` و `help` (بدون dispatch بر اساس `basename "$0"`). |
| `uninstall` | راه‌انداز حذف مخصوص لینوکس هم‌شکل `install`: در صورت وجود `linux/uninstall.sh` محلی آن را اجرا می‌کند، یا **فقط** `linux/uninstall.sh` را با `curl` در پوشه موقت دانلود، اجرا (با انتقال گزینه‌هایی مثل `--dry-run`) و پاک می‌کند. سایر سیستم‌عامل‌ها را با کد `1` رد می‌کند. |
| `linux/uninstall.sh` | حذف‌کننده ۱۰۰٪ مستقل (بدون نیاز به وجود یا سالم بودن `~/.local/bin/dns`). تغییرات فعال `openresolv`، `NetworkManager` و `systemd-resolved` (جدید و قدیمی) را برگردانده و ری‌لود می‌کند، همه فایل‌های برنامه، آثار قدیمی و فایل‌های موقت را پاک می‌کند، `$CONFIG_DIR` خالی را با `rmdir` حذف می‌کند، از `--dry-run` پشتیبانی می‌کند، در پایان راستی‌آزمایی انجام می‌دهد و اگر چیزی باقی بماند با دستورات دستی و کد `1` خارج می‌شود. |

## ۲. رفتار گام‌به‌گام

### نصب و به‌روزرسانی
۱. پوشه `$DNS_BIN_DIR` (پیش‌فرض: `$HOME/.local/bin`) را می‌سازد.
۲. فایل `linux/bin/dns` را با دسترسی `0755` در `$BIN_DIR/dns` کپی می‌کند.
۳. هیچ پیوند نمادین قدیمی (`dnsctl`، `dns-on`، `dns-off`، `dns-set`، `dns-status`) **نمی‌سازد**.
۴. به‌روزرسانی مشابه نصب مجدد است و فایل `~/.config/dns/config` شما دست‌نخورده می‌ماند.
۵. پیام‌های `[OK]`/`[INFO]`/`[WARN]` تأیید می‌کنند که هیچ فایل راه‌اندازی پوسته یا تنظیم DNS سیستم تغییر نکرده است.

### ذخیره‌سازی در Home و مدیریت امن `sudo`
- فایل پیکربندی شخصی در `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config` (پوشه `0700`، فایل `0600`) ذخیره می‌شود.
- **هیچ فایل پیکربندی ماندگاری** در `/etc` ساخته نمی‌شود.
- هنگام اجرا با `sudo` (`id -u` برابر `0` و مقدار غیرخالی و غیر `root` برای `SUDO_USER`)، برنامه و `linux/uninstall.sh` پوشه Home کاربر فراخواننده را از طریق `getent passwd "$SUDO_USER"` (با اعتبارسنجی مسیر مطلق و وجود پوشه) می‌یابند و از `/root` استفاده نمی‌کنند.
- هنگام نوشتن `config`، وجود symlink در `$CONFIG_DIR` یا `$CONFIG_FILE` رد می‌شود (کد `10`) و در حالت `sudo` مالکیت `UID:GID` کاربر اصلی حفظ می‌شود.

### ترتیب تشخیص مدیر DNS
تابع `detect_backend()` مدیران را به این ترتیب بررسی می‌کند (با افزودن `${ROOT}/usr/sbin:${ROOT}/sbin` به `PATH`):
۱. **`openresolv`**: دستور `resolvconf` در `PATH` باشد، مسیر واقعی آن (`readlink -f`) شامل `resolvectl` نباشد، و شامل `openresolv` باشد یا `/etc/resolvconf.conf` وجود داشته باشد.
۲. **`NetworkManager`**: دستور `nmcli` در `PATH` باشد و `nmcli -t -f RUNNING general` برابر `running` باشد.
۳. **`systemd-resolved`**: دستور `resolvectl` در `PATH` باشد و `resolvectl status` با کد `0` خارج شود.

### `dns set [--no-verify] <ip|preset> [ip...]`
۱. ورودی را پیش از تغییر هر فایل اعتبارسنجی می‌کند: یک پیش‌تنظیم (`cloudflare`، `google`، `quad9`) یا یک یا چند IPv4/IPv6 معتبر (شامل IPv4-mapped IPv6 مانند `::ffff:1.1.1.1`). صفر پیشرو (`01.1.1.1`)، IPv6 نامعتبر و نام دامنه رد می‌شوند.
۲. اگر DNS سفارشی **خاموش** باشد: `SERVERS="..."` را به‌صورت اتمیک و **بدون `sudo` یا قفل** در `$CONFIG_FILE` (`0600`) ذخیره می‌کند.
۳. اگر DNS سفارشی **روشن** باشد: با `sudo` سطح دسترسی می‌گیرد، قفل `/run/dns.lock` (`0600`) را می‌گیرد، سرورهای قبلی را ثبت و بازگشت را مسلح می‌کند، سرورهای جدید را اعمال و بررسی می‌کند (مگر `--no-verify`) و در حالی که بازگشت هنوز فعال است `$CONFIG_FILE` را می‌نویسد. در صورت خطای نوشتن (از جمله symlink) یا دریافت سیگنال، DNS قبلی بازگردانی می‌شود.
۴. اگر نشانی IP خصوصی/داخلی باشد (`10.x`، `172.16-31.x`، `192.168.x`، `127.x`، `169.254.x`، `100.64-127.x`، `::1`، `fc`/`fd`، `fe80:`)، یک یادآوری غیرمسدودکننده برای استفاده از `--no-verify` یا `DNS_TEST_DOMAIN` در شبکه‌های ایزوله نمایش می‌دهد.

### `dns on [--no-verify]`
۱. هرگونه آرگومان موضعی را با کد `1` رد می‌کند.
۲. ابتدا `$CONFIG_FILE` را می‌خواند. اگر هنوز هیچ DNS شخصی معتبری ذخیره نشده باشد، فوراً متوقف می‌شود (کد `5`، **بدون** درخواست `sudo` و **بدون** استفاده از DNS عمومی شخص ثالث) و راهنمایی می‌کند ابتدا `dns set <ip>` را اجرا کنید.
۳. در صورت نیاز با `sudo` دسترسی و قفل `/run/dns.lock` را می‌گیرد، دوباره `$CONFIG_FILE` کاربر فراخواننده را می‌خواند، مدیر DNS را تشخیص داده، سرورها را اعمال و `verify_lookup` را اجرا می‌کند:
   - مگر با `--no-verify`، تا ۳ تلاش با مکث `0.2s` و `0.5s` و مهلت `1s` برای هر تلاش.
   - در حالت `systemd-resolved` (و خالی بودن `DNS_ROOT`) از `resolvectl query "$TEST_DOMAIN"` و در سایر حالت‌ها از `getent hosts "$TEST_DOMAIN"` استفاده می‌کند.
   - در صورت خطای اعمال (`7`)، خطای lookup (`8`) یا سیگنال `INT`/`TERM`/`HUP` (`9`)، دقیقاً به وضعیت قبلی بازمی‌گردد و نتیجه را شفاف اعلام می‌کند.

### `dns off`
۱. با `sudo` دسترسی و قفل `/run/dns.lock` را می‌گیرد.
۲. اگر نه ورودی جدید (`dns`) و نه ورودی قدیمی (`dnsctl`) فعال نباشد، `[SKIP] Custom DNS is already off` چاپ و با کد `0` خارج می‌شود.
۳. ورودی فعال را حذف و مدیر DNS را فوراً ری‌لود یا بازگردانی می‌کند (`resolvconf -d`، حذف `99-dns.conf`/`99-dnsctl.conf` و `nmcli general reload conf`، یا `resolvectl revert <iface>` و حذف فایل وضعیت).

### `dns status [--fast]` و `dns presets`
- `dns status [--fast]`: فقط‌خواندنی، بدون `sudo` و بدون قفل. ۶ خط چاپ می‌کند: `Custom DNS`، `Servers`، `Saved`، `Config`، `Manager` و `Lookup` (`ok`/`failed`/`skipped`). در صورت وجود `/etc/dnsctl.conf` یا override قدیمی `dnsctl` هشدار می‌دهد.
- `dns presets`: فقط‌خواندنی و بدون `sudo`. پیش‌تنظیم‌های اختیاری (`cloudflare`، `google`، `quad9`) را نمایش می‌دهد.

### حذف نصب (`dns uninstall`، `./uninstall`، `curl ... | bash`)
هر دو مسیر `linux/uninstall.sh` و `dns uninstall` دقیقاً یک قرارداد مستقل را اجرا می‌کنند (با پشتیبانی از `--dry-run`):
۱. **بازگردانی `openresolv`**: حذف رابط‌های فعال `dns` و قدیمی `dnsctl` با `resolvconf -d`.
۲. **بازگردانی `NetworkManager`**: حذف `99-dns.conf`، قدیمی `99-dnsctl.conf` و فایل‌های موقت `*.??????`؛ اجرای `nmcli general reload conf` در صورت فعال بودن NetworkManager (یا چاپ `[WARN]` اگر متوقف است).
۳. **بازگردانی `systemd-resolved`**: خواندن `INTERFACE=...` از `/run/dns.resolved.state` و `/run/dnsctl.resolved.state`، اجرای `resolvectl revert <iface>` و حذف فایل‌های وضعیت و موقت `*.??????`.
۴. **حذف فایل‌های اجرا و قدیمی**: `/run/dns.lock`، `/run/dnsctl.lock`، `/etc/dnsctl.conf` و `/etc/dnsctl.conf.??????`.
۵. **حذف باینری و میانبرهای قدیمی**: `$BIN_DIR/{dns,dnsctl,dns-on,dns-off,dns-set,dns-status}` (شامل symlinkهای شکسته).
۶. **حذف تنظیمات Home**: `$CONFIG_DIR/config` و `$CONFIG_DIR/config.??????`؛ اجرای `rmdir "$CONFIG_DIR"` فقط در صورت خالی بودن (فایل‌های غیرمرتبط کاربر دست‌نخورده می‌مانند).
۷. **راستی‌آزمایی نهایی**: همه مسیرها و وضعیت بکندها دوباره بررسی می‌شوند. فقط در صورت تمیزی ۱۰۰٪ کد `0` برمی‌گردد؛ در غیر این صورت هر مورد باقیمانده به‌همراه دستور بازگردانی دستی چاپ و کد `1` بازگردانده می‌شود.

## ۳. متغیرهای محیطی و گزینه‌ها

| نام | پیش‌فرض | کاربرد |
| --- | --- | --- |
| `DNS_BIN_DIR` | `$HOME/.local/bin` | مسیر نصب/حذف باینری |
| `DNS_CONFIG_DIR` | `${XDG_CONFIG_HOME:-$HOME/.config}/dns` | پوشه پیکربندی هر کاربر در Home |
| `DNS_TEST_DOMAIN` | `example.com` | دامنه تست lookup در `dns on`، `dns set` و `dns status` |
| `DNS_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | نشانی پایه دانلود در `install` و `uninstall` |
| `DNS_ROOT` | *(خالی)* | پیشوند ریشه برای تست ایزوله (`/etc`، `/run`، `/usr/sbin`، `/sbin`) |
| `--no-verify` | *(غیرفعال)* | رد کردن تست lookup در `dns on` و `dns set` |
| `--fast` | *(غیرفعال)* | رد کردن تست `1s` در `dns status` |
| `--dry-run` | *(غیرفعال)* | پیش‌نمایش تمام مراحل حذف با برچسب `[DRY-RUN]` بدون اعمال تغییر |

## ۴. فایل‌ها و پوشه‌های لمس‌شده

| مسیر | عملیات | کاربرد | زمان انجام |
| --- | --- | --- | --- |
| `~/.local/bin/dns` (`$DNS_BIN_DIR/dns`) | ایجاد (`0755`) / حذف | اسکریپت اجرایی واحد | ایجاد در نصب؛ حذف در uninstall |
| `~/.config/dns` (`$DNS_CONFIG_DIR`) | ایجاد (`0700`) / `rmdir` در صورت خالی بودن | پوشه تنظیمات شخصی کاربر | ایجاد در `dns set`؛ حذف در uninstall اگر خالی باشد |
| `~/.config/dns/config` | ایجاد / بازنویسی (`0600`) / حذف | ذخیره `SERVERS="..."` شخصی | نوشتن در `dns set`؛ خواندن در `dns on`/`status`؛ حذف در uninstall |
| `~/.config/dns/config.??????` | ایجاد / تغییر نام / حذف | فایل موقت نوشتن اتمیک | حین `dns set`؛ پاکسازی در uninstall |
| `/tmp/tmp.*` (`mktemp -d`) | ایجاد / حذف | پوشه دانلود موقت | نصب/حذف از راه دور با `curl \| bash`؛ حذف هنگام خروج |
| `/run/dns.lock` | ایجاد (`0600`) / قفل / حذف | قفل گذرا برای جلوگیری از اجرای هم‌زمان | دستورات تغییردهنده؛ حذف در uninstall |
| `/etc/NetworkManager/conf.d/99-dns.conf` | ایجاد (`0644`) / حذف | فایل گذرای NetworkManager | فقط در حالت روشن `dns on`؛ حذف در `dns off`، بازگشت یا uninstall |
| `/run/resolvconf/interfaces/dns` | ایجاد / حذف (توسط `resolvconf`) | ورودی گذرای `openresolv` | فقط در حالت روشن `dns on`؛ حذف در `dns off`، بازگشت یا uninstall |
| `/run/dns.resolved.state` | ایجاد (`0644`) / حذف | وضعیت گذرای `systemd-resolved` | فقط در حالت روشن `dns on`؛ حذف در `dns off`، بازگشت یا uninstall |
| `/etc/resolv.conf` | خواندن | نمایش `nameserver`های فعال | `dns status` |
| مسیرهای قدیمی (`dnsctl`, `dns-*`, `/etc/dnsctl.conf*`, `99-dnsctl.conf*`, `/run/dnsctl.*`) | تشخیص / حذف | پاکسازی آثار نسخه‌های قبلی | فقط در uninstall (هرگز توسط `dns` ساخته نمی‌شوند) |

## ۵. تغییرات سیستم‌عامل و سطح دسترسی

- **بدون نیاز به `root` / `sudo`**: `install`، `linux/install.sh`، `dns set` (در حالت خاموش)، `dns status`، `dns presets`، `dns help`، `dns on` در حالت تنظیم‌نشده (پیش از درخواست `sudo` متوقف می‌شود) و `--dry-run` روی فایل‌های کاربر.
- **نیازمند `root` / `sudo`**: `dns on`، `dns off`، `dns set` (در حالت روشن)، و بازگردانی/حذف overrideها، قفل‌ها و فایل‌های قدیمی `/etc` در uninstall.
- **سرویس‌ها و پوسته**: بدون systemd unit، بدون cron، بدون پردازش پس‌زمینه و بدون ویرایش فایل‌های shell rc.

## ۶. ماندگاری پس از ریبوت و بازگردانی دستی

- **پس از ریبوت ماندگار نیستند**: رابط `openresolv` (`dns`)، تنظیمات لینک `systemd-resolved` (`resolvectl dns` و `/run/dns.resolved.state`) و `/run/dns.lock`.
- **پس از ریبوت ماندگار هستند**: `~/.config/dns/config` (در بوت به‌صورت خودکار فعال نمی‌شود) و `/etc/NetworkManager/conf.d/99-dns.conf` (در صورت فعال بودن NetworkManager تا اجرای `dns off` یا uninstall).
- **بازگردانی دستی** (در صورت شکست بازگردانی خودکار):
  - `openresolv`: `sudo resolvconf -d dns` (قدیمی: `sudo resolvconf -d dnsctl`)
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dns.conf /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state /run/dnsctl.resolved.state`

## ۷. عیب‌یابی (کدهای خروج)

| کد خروج | علت | راه‌حل |
| --- | --- | --- |
| `1` | دستور/گزینه نامعتبر، سیستم‌عامل غیرلینوکسی یا حذف ناقص | خروجی `dns help` یا دستورات بازیابی دستی چاپ‌شده در uninstall را بررسی کنید. |
| `2` | نیاز به دسترسی `root` و نبود `sudo` | با کاربر `root` اجرا کنید یا `sudo` نصب کنید. |
| `3` | مدیر DNS پشتیبانی‌شده پیدا نشد | از فعال بودن `openresolv`، `NetworkManager` یا `systemd-resolved` مطمئن شوید. |
| `4` | نشانی IP نامعتبر یا پیش‌تنظیم ناشناخته | IPv4/IPv6 معتبر (بدون نام دامنه یا صفر پیشرو مانند `01.1.1.1`) یا یکی از موارد `dns presets` را بدهید. |
| `5` | سرور مشخص نشده یا DNS شخصی هنوز تنظیم نشده است | پیش از `dns on` دستور `dns set <ip> [ip...]` را اجرا کنید. |
| `6` | دستور هم‌زمان دیگری قفل `/run/dns.lock` را در اختیار دارد | منتظر پایان دستور قبلی بمانید. |
| `7` | خطا در اعمال/بازگردانی از طریق مدیر DNS | وضعیت `nmcli general`، `resolvectl status` یا `resolvconf` را بررسی کنید. |
| `8` | شکست بررسی lookup (بازگشت خودکار انجام شد) | اتصال را بررسی کنید، `DNS_TEST_DOMAIN` را تنظیم کنید یا در شبکه خصوصی `--no-verify` بزنید. |
| `9` | قطع با سیگنال (`INT`/`TERM`/`HUP`) | بازگشت خودکار انجام شد؛ با `dns status` بررسی کنید. |
| `10` | خطای نوشتن/قفل یا وجود symlink ناامن | فضای دیسک و دسترسی را بررسی کنید و مطمئن شوید `~/.config/dns/config` یک symlink نیست. |

</div>
