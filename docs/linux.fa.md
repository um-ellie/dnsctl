<div dir="rtl">

[English](linux.md) | **فارسی** | [بازگشت به README](../README.fa.md)

# dnsctl — راهنمای کامل لینوکس

این مستند رفتار دقیق `dnsctl` را در لینوکس مستقیماً بر اساس کدهای `install`، `linux/install.sh`، `linux/uninstall.sh` و `linux/bin/dnsctl` توضیح می‌دهد.

## ۱. اجزای برنامه

| بخش | نقش |
| --- | --- |
| `install` | نصب‌کننده مخصوص لینوکس: در لینوکس، اگر `linux/install.sh` به‌صورت محلی وجود داشته باشد آن را اجرا می‌کند؛ در غیر این صورت `linux/install.sh` و `linux/bin/dnsctl` را با `curl` در یک پوشه موقت (`mktemp -d`) دانلود و اجرا کرده و در پایان پاک می‌کند. سایر سیستم‌عامل‌ها را با کد خروج `1` رد می‌کند. |
| `linux/install.sh` | فایل `dnsctl` را با دسترسی `0755` در `~/.local/bin` (یا `$DNSCTL_BIN_DIR`) نصب کرده و پیوندهای نمادین `dns-on`، `dns-off`، `dns-set` و `dns-status` را می‌سازد. اگر `$BIN_DIR` در `$PATH` نباشد، یادآوری چاپ می‌کند. |
| `linux/bin/dnsctl` | اسکریپت اصلی Bash (`set -euo pipefail`). دستور را از روی `basename "$0"` یا آرگومان اول تشخیص می‌دهد. |
| `linux/uninstall.sh` | در صورت وجود `$BIN_DIR/dnsctl`، دستور `dnsctl _purge` را اجرا می‌کند (غیرفعال‌سازی DNS و حذف فایل‌های پیکربندی/اجرا)، باینری و پیوندها را از `$BIN_DIR` پاک می‌کند، و اگر `dnsctl` از قبل حذف شده باشد فایل‌های باقیمانده را مستقیماً پاک می‌کند. |

## ۲. رفتار گام‌به‌گام

### نصب و به‌روزرسانی
۱. پوشه `$DNSCTL_BIN_DIR` (پیش‌فرض: `$HOME/.local/bin`) را می‌سازد.
۲. فایل `linux/bin/dnsctl` را با دسترسی `0755` در `$BIN_DIR/dnsctl` کپی می‌کند.
۳. پیوندهای نمادین `dns-on`، `dns-off`، `dns-set` و `dns-status` را به `dnsctl` متصل می‌کند.
۴. به‌روزرسانی دقیقاً مشابه نصب مجدد است: اجرای دوباره `install` یا `./linux/install.sh` فایل `$BIN_DIR/dnsctl` را جایگزین کرده و پیوندها را تازه می‌کند بدون آن‌که `/etc/dnsctl.conf` تغییر کند.

### ترتیب تشخیص مدیر DNS
تابع `detect_backend()` با افزودن `${ROOT}/usr/sbin:${ROOT}/sbin` به `PATH`، مدیران را به این ترتیب بررسی می‌کند:
۱. **`openresolv`**: دستور `resolvconf` در `PATH` باشد، مسیر واقعی آن (`readlink -f`) شامل `resolvectl` نباشد، و فایل باینری شامل `openresolv` باشد یا `/etc/resolvconf.conf` وجود داشته باشد.
۲. **`NetworkManager`**: دستور `nmcli` در `PATH` باشد و خروجی `nmcli -t -f RUNNING general` برابر `running` باشد.
۳. **`systemd-resolved`**: دستور `resolvectl` در `PATH` باشد و `resolvectl status` با کد `0` خارج شود.

### `dns-set [--no-verify] <server|preset> [server...]`
۱. اگر کاربر `root` نباشد، با `sudo -- "$0" "$@"` سطح دسترسی می‌گیرد و قفل غیرمسدودکننده `flock` را روی `/run/dnsctl.lock` (دسترسی `0600`) می‌گیرد.
۲. ورودی‌ها را اعتبارسنجی می‌کند: یک نام پیش‌تنظیم (`cloudflare`، `google`، `quad9`) یا یک یا چند نشانی معتبر IPv4/IPv6 (از جمله IPv4-mapped IPv6 مانند `::ffff:1.1.1.1`). بخش‌های با صفر پیشرو (مانند `01.1.1.1`) و نام دامنه رد می‌شوند.
۳. بررسی می‌کند که آیا مدیر DNS فعال است و `dnsctl` هم‌اکنون روشن است (`backend_status`):
   - اگر **روشن** باشد: وضعیت فعلی (`PREV_ACTIVE` / `PREV_SERVERS`) را ذخیره و بازگشت را مسلح (`ROLLBACK_ARMED=1`) می‌کند، سرورهای جدید را اعمال کرده و `verify_lookup` را اجرا می‌کند (مگر `--no-verify` داده شده باشد). در `systemd-resolved` اگر رابط پیش‌فرض شبکه (`ip route show default` / `ip -6 route show default`) تغییر کرده باشد، ابتدا رابط قبلی را بازگردانی (`revert`) می‌کند.
   - اگر **خاموش** باشد: تغییری در DNS سیستم اعمال نمی‌کند.
۴. در حالی که `ROLLBACK_ARMED=1` هنوز فعال است، `SERVERS="..."` را به‌صورت اتمیک در `/etc/dnsctl.conf` (`0644` و مالک `0:0`) می‌نویسد. در صورت خطای نوشتن یا دریافت سیگنال (`INT`/`TERM`/`HUP`) حین ذخیره، تغییر DNS اعمال‌شده بازگردانی می‌شود (کد خروج `10` یا `9`).

### `dns-on [--no-verify]`
۱. هرگونه آرگومان موضعی (مانند نشانی IP) را با کد `1` رد کرده و یادآوری می‌کند ابتدا `dns-set` را اجرا کنید.
۲. در صورت نیاز با `sudo` دسترسی `root` و قفل `flock` روی `/run/dnsctl.lock` را می‌گیرد.
۳. مدیر DNS را تشخیص می‌دهد (در نبود مدیر معتبر با کد `3` خارج می‌شود).
۴. فایل `/etc/dnsctl.conf` را می‌خواند (در صورت نبود، خواندن‌نشدن یا خرابی فایل، به `cloudflare`: `1.1.1.1 1.0.0.1` برمی‌گردد).
۵. سرورهای فعال قبلی را ثبت کرده، سرورهای هدف را اعمال می‌کند و `verify_lookup` را اجرا می‌کند:
   - مگر با `--no-verify`، تا ۳ بار تلاش می‌کند (مکث `0.2s` و `0.5s`، هر تلاش با مهلت `1s`).
   - راستی‌آزمایی همیشه از طریق resolver واقعی سیستم انجام می‌شود: `resolvectl query "$TEST_DOMAIN"` (در حالت `systemd-resolved` و نبود `DNSCTL_ROOT`) یا `getent hosts "$TEST_DOMAIN"`.
   - در صورت خطای اعمال (کد `7`)، خطای lookup (کد `8`) یا سیگنال `INT`/`TERM`/`HUP` (کد `9`)، به وضعیت دقیق قبلی بازمی‌گردد.

### `dns-off`
۱. با `sudo` دسترسی `root` و قفل `flock` روی `/run/dnsctl.lock` را می‌گیرد.
۲. مدیر DNS را تشخیص می‌دهد. اگر `dnsctl` خاموش باشد، پیام `Custom DNS is already off` چاپ و با کد `0` خارج می‌شود.
۳. ورودی `dnsctl` را از مدیر فعال حذف می‌کند (`resolvconf -d dnsctl`، حذف `/etc/NetworkManager/conf.d/99-dnsctl.conf` و `nmcli general reload conf`، یا `resolvectl revert <iface>` و حذف `/run/dnsctl.resolved.state`).

### `dns-status [--fast]` و `dnsctl presets`
- `dns-status [--fast]`: نیازی به `root` یا `flock` ندارد و ۵ خط چاپ می‌کند:
  ۱. `Custom DNS` (`on` / `off`)
  ۲. `Servers` (استخراج‌شده از `/etc/resolv.conf`، یا از مدیر در حالت `on`، یا `none`)
  ۳. `Saved` (از `/etc/dnsctl.conf` یا `none`)
  ۴. `Manager` (`openresolv`، `NetworkManager`، `systemd-resolved` یا `unknown`)
  ۵. `Lookup` (`ok` / `failed` با `timeout 1 getent hosts "$TEST_DOMAIN"`، یا `skipped` در صورت استفاده از `--fast`)
- `dnsctl presets`: نیازی به `root` ندارد و `cloudflare`، `google` و `quad9` را با IPهایشان نمایش می‌دهد.

### حذف نصب (`linux/uninstall.sh`)
۱. اگر `$BIN_DIR/dnsctl` قابل اجرا باشد، دستور `"$BIN_DIR/dnsctl" _purge` را اجرا می‌کند (که در صورت نیاز با `sudo` دسترسی می‌گیرد، DNS سفارشی را غیرفعال و `/etc/dnsctl.conf`، `/run/dnsctl.lock`، `/run/dnsctl.resolved.state` و `/etc/NetworkManager/conf.d/99-dnsctl.conf` را حذف می‌کند).
۲. اگر `dnsctl` موجود نباشد، این ۴ فایل را مستقیماً (در صورت نیاز با `sudo`) پاک می‌کند.
۳. فایل‌های `$BIN_DIR/dnsctl`، `dns-on`، `dns-off`، `dns-set` و `dns-status` را حذف می‌کند.

## ۳. متغیرهای محیطی و گزینه‌ها

| نام | پیش‌فرض | کاربرد |
| --- | --- | --- |
| `DNSCTL_BIN_DIR` | `$HOME/.local/bin` | مسیر نصب/حذف برای `install.sh` و `uninstall.sh` |
| `DNSCTL_TEST_DOMAIN` | `example.com` | دامنه مورد استفاده برای تست lookup در `dns-on`، `dns-set` و `dns-status` |
| `DNSCTL_ROOT` | *(خالی)* | پیشوند ریشه برای تست ایزوله (افزوده‌شده پیش از `/etc`، `/run`، `/usr/sbin`، `/sbin`) |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | نشانی پایه برای دانلود از راه دور در `install` |
| `--no-verify` | *(غیرفعال)* | رد کردن بررسی lookup در `dns-on` و `dns-set` |
| `--fast` | *(غیرفعال)* | رد کردن تست `1s` در `dns-status` (`Lookup     : skipped`) |

## ۴. فایل‌ها و پوشه‌های لمس‌شده

| مسیر | عملیات | کاربرد | زمان انجام |
| --- | --- | --- | --- |
| `~/.local/bin` (`$DNSCTL_BIN_DIR`) | ایجاد (در صورت نبود) | نگهداری باینری `dnsctl` و پیوندهای دستورات | `linux/install.sh` |
| `~/.local/bin/dnsctl` | ایجاد / بازنویسی (`0755`) / حذف | اسکریپت اجرایی اصلی | در نصب ایجاد و در `uninstall.sh` حذف می‌شود |
| `~/.local/bin/dns-on`, `dns-off`, `dns-set`, `dns-status` | ایجاد / بازنویسی (symlink) / حذف | میانبرهای متصل به `dnsctl` | در نصب ایجاد و در `uninstall.sh` حذف می‌شوند |
| `/tmp/tmp.*` (`mktemp -d`) | ایجاد / حذف | پوشه موقت دانلود در نصب از راه دور | نصب با `curl \| bash`؛ پاک‌سازی هنگام خروج |
| `/run/dnsctl.lock` | ایجاد (`0600`) / قفل / حذف | جلوگیری از اجرای هم‌زمان دستورات تغییردهنده | `dns-on`، `dns-off`، `dns-set`، `_purge`؛ حذف در `uninstall.sh` |
| `/etc/dnsctl.conf` | ایجاد / خواندن / بازنویسی (`0644`) / حذف | ذخیره `SERVERS="..."` | نوشتن در `dns-set`؛ خواندن در `dns-on` و `dns-status`؛ حذف در `uninstall.sh` |
| `/etc/dnsctl.conf.<XXXXXX>` (و فایل‌های `*.XXXXXX`) | ایجاد (`0644`) / تغییر نام / حذف | فایل موقت نوشتن اتمیک | حین `write_atomic`؛ جایگزینی نهایی یا پاک‌سازی در خروج/سیگنال |
| `/etc/NetworkManager/conf.d/99-dnsctl.conf` | ایجاد / خواندن / بازنویسی (`0644`) / حذف | فایل تنظیم `[global-dns-domain-*]` برای NetworkManager | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off`، بازگشت یا `uninstall.sh` |
| `/run/resolvconf/interfaces/dnsctl` | ایجاد / خواندن / حذف (توسط `resolvconf`) | رکورد رابط `dnsctl` در `openresolv` | مدیریت‌شده با `resolvconf -m 0 -x -a dnsctl` و `resolvconf -d dnsctl` |
| `/run/dnsctl.resolved.state` | ایجاد / خواندن / حذف (`0644`) | نگهداری `INTERFACE` و `SERVERS` برای `systemd-resolved` | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off`، بازگشت یا `uninstall.sh` |
| `/etc/resolv.conf` | خواندن | خواندن `nameserver`های فعال در `dns-status` | `dns-status` |

## ۵. تغییرات سیستم‌عامل و سطح دسترسی

- **نیازمند `root` / `sudo`**: دستورات `dns-on`، `dns-off`، `dns-set` و `dnsctl _purge` (به‌طور خودکار با `sudo` اجرا می‌شوند) و حذف فایل‌های `/etc` و `/run` در `uninstall.sh` در صورت نبود دسترسی نوشتن.
- **بدون نیاز به `root`**: `linux/install.sh` (نصب در `~/.local/bin`)، `dns-status`، `dnsctl presets` و `--help`.
- **سرویس‌ها و تنظیمات سیستم**: هیچ سرویس systemd، cron یا پردازش پس‌زمینه‌ای ایجاد نمی‌شود. تغییرات فقط از طریق `resolvconf`، `nmcli general reload conf` یا `resolvectl dns` / `resolvectl revert` اعمال می‌شوند.
- **پوسته و `PATH`**: اسکریپت `linux/install.sh` فایل‌های shell rc را **ویرایش نمی‌کند**؛ فقط اگر `$BIN_DIR` در `$PATH` نباشد پیام راهنما چاپ می‌کند.

## ۶. ماندگاری پس از ریبوت، پشتیبان‌گیری و بازگردانی دستی

- **پس از ریبوت ماندگار نیستند**:
  - وضعیت رابط `openresolv` (`/run/resolvconf/interfaces/dnsctl`)
  - تنظیمات هر لینک `systemd-resolved` (`resolvectl dns` و `/run/dnsctl.resolved.state`)
  - فایل قفل (`/run/dnsctl.lock`)
- **پس از ریبوت ماندگار هستند**:
  - `/etc/dnsctl.conf` (فهرست سرورهای ذخیره‌شده را نگه می‌دارد؛ هنگام بوت به‌طور خودکار فعال **نمی‌شود**).
  - `/etc/NetworkManager/conf.d/99-dnsctl.conf` (در صورت استفاده از `NetworkManager` تا زمان اجرای `dns-off` یا `uninstall.sh` باقی می‌ماند).
- **پشتیبان‌گیری و بازگشت خودکار**: در هر تغییر، سرورهای فعال قبلی `dnsctl` در حافظه (`PREV_ACTIVE`، `PREV_SERVERS`) ثبت شده و در صورت خطای اعمال، خطای lookup، خطای ذخیره فایل پیکربندی یا سیگنال قطع بازگردانی می‌شوند. فایل‌های دیگر NetworkManager و رابط‌های دیگر `resolvconf` دست‌نخورده می‌مانند.
- **بازگردانی دستی** (اگر `dns-off` قابل اجرا نباشد):
  - `openresolv`: `sudo resolvconf -d dnsctl`
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dnsctl.resolved.state`

## ۷. عیب‌یابی (کدهای خروج)

| کد خروج | پیام خطا / علت | راه‌حل |
| --- | --- | --- |
| `1` | `Unknown option...` یا `Unknown command...` | نحو دستور را با `dnsctl --help` یا `<command> --help` بررسی کنید (سرورها را به `dns-set` بدهید، نه `dns-on`). |
| `2` | `Root privileges required and sudo is not installed.` | با کاربر `root` اجرا کنید یا `sudo` نصب کنید. |
| `3` | `No supported DNS manager found...` | مطمئن شوید `openresolv`، `NetworkManager` در حال اجرا یا `systemd-resolved` فعال است. |
| `4` | `Invalid DNS IP address or unknown preset...` | از `cloudflare`، `google`، `quad9` یا IPv4/IPv6 معتبر استفاده کنید (نام دامنه یا صفر پیشرو مانند `01.1.1.1` مجاز نیست). |
| `5` | `No DNS servers specified...` | دست‌کم یک پیش‌تنظیم یا نشانی IP به `dns-set` بدهید. |
| `6` | `Another dnsctl command is already running.` | منتظر پایان پردازش هم‌زمان دارای قفل `/run/dnsctl.lock` بمانید. |
| `7` | `Failed to apply/restore DNS via <backend>` | سلامت مدیر DNS را با `nmcli general`، `resolvectl status` یا `resolvconf` بررسی کنید. |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | سرورهای هدف نتوانستند `DNSCTL_TEST_DOMAIN` را از طریق resolver سیستم حل کنند. اتصال را بررسی کنید، `DNSCTL_TEST_DOMAIN` را تغییر دهید یا `--no-verify` بزنید. |
| `9` | `Interrupted by signal; previous DNS preserved.` | دستور با `SIGINT`/`SIGTERM`/`SIGHUP` متوقف شد و بازگشت خودکار انجام گرفت. |
| `10` | `Failed to write config file` یا خطای قفل | فضای دیسک و سطح دسترسی `/etc` و `/run` را بررسی کنید. |

</div>
