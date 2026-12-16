[English](linux.md) | **فارسی** | [← بازگشت به README](../README.fa.md)

<div dir="rtl">

# dnsctl — راهنمای کامل لینوکس

این سند رفتار دقیق `dnsctl` در لینوکس را کاملاً منطبق بر کدهای `install`، `linux/install.sh`، `linux/uninstall.sh` و `linux/bin/dnsctl` توضیح می‌دهد.

## ۱. اجزای برنامه

</div>

| Component | Role |
| --- | --- |
| `install` | اسکریپت نصب یکپارچه: در لینوکس یا `linux/install.sh` محلی را اجرا می‌کند یا با `curl` فایل‌های `linux/install.sh` و `linux/bin/dnsctl` را در پوشه موقت (`mktemp -d`) دانلود، اجرا و سپس پاک می‌کند. |
| `linux/install.sh` | فایل `dnsctl` را با سطح دسترسی `0755` در `~/.local/bin` (یا `$DNSCTL_BIN_DIR`) نصب کرده و symlinkهای `dns-on`، `dns-off`، `dns-set` و `dns-status` را می‌سازد. |
| `linux/bin/dnsctl` | اسکریپت اصلی Bash (`set -euo pipefail`). دستور را از روی نام فایل فراخوانی‌شده (`basename "$0"`) یا آرگومان اول تشخیص می‌دهد. |
| `linux/uninstall.sh` | وضعیت را با `dns-status` چک می‌کند؛ اگر فعال باشد `dns-off` را اجرا می‌کند، فایل‌ها و symlinkها را از `$BIN_DIR` پاک می‌کند و `/etc/dnsctl.conf`، `/run/dnsctl.lock` و `/run/dnsctl.resolved.state` را حذف می‌کند (در صورت نیاز با `sudo`). |

<div dir="rtl">

## ۲. عملکرد گام‌به‌گام

### نصب و به‌روزرسانی
۱. پوشه `$DNSCTL_BIN_DIR` (پیش‌فرض: `$HOME/.local/bin`) ساخته می‌شود.
۲. فایل `linux/bin/dnsctl` با دسترسی `0755` در `$BIN_DIR/dnsctl` کپی می‌شود.
۳. پیوندهای نمادین (symlink) `dns-on`، `dns-off`، `dns-set` و `dns-status` به `dnsctl` متصل می‌شوند.
۴. برای **به‌روزرسانی** کافی است دوباره `install` یا `./linux/install.sh` را اجرا کنید؛ باینری و symlinkها بازنویسی می‌شوند و `/etc/dnsctl.conf` دست‌نخورده می‌ماند.

### ترتیب تشخیص مدیر DNS
تابع `detect_backend()` مدیرها را به ترتیب زیر بررسی می‌کند:
۱. **`openresolv`**: دستور `resolvconf` موجود باشد، مسیر واقعی آن (`readlink -f`) شامل `resolvectl` نباشد، و یا خود باینری شامل `openresolv` باشد یا فایل `/etc/resolvconf.conf` وجود داشته باشد.
۲. **`NetworkManager`**: دستور `nmcli` موجود باشد و خروجی `nmcli -t -f RUNNING general` برابر `running` باشد.
۳. **`systemd-resolved`**: دستور `resolvectl` موجود باشد و `resolvectl status` با کد `0` خارج شود.

### دستور `dns-set [--no-verify] <server|preset> [server...]`
۱. اگر کاربر غیر از `root` باشد با `sudo -- "$0" "$@"` دسترسی می‌گیرد و قفل غیرمسدودکننده `flock` روی `/run/dnsctl.lock` می‌گذارد.
۲. ورودی را اعتبارسنجی می‌کند: یک preset (`cloudflare`، `google`، `quad9`) یا یک یا چند آدرس معتبر IPv4/IPv6 (از جمله IPv4-mapped IPv6 مانند `::ffff:1.1.1.1`).
۳. بررسی می‌کند که آیا DNS سفارشی هم‌اکنون فعال است یا خیر (`backend_status`):
   - اگر **فعال** باشد: وضعیت فعلی را ذخیره می‌کند، سرورهای جدید را اعمال می‌کند و تست اتصال (`verify_lookup`) را انجام می‌دهد (مگر `--no-verify` داده شده باشد). در صورت خطا یا سیگنال، به وضعیت قبلی برمی‌گردد.
   - اگر **غیرفعال** باشد: تغییری در سیستم اعمال نمی‌کند.
۴. فایل `/etc/dnsctl.conf` را به‌صورت اتمی با دسترسی `0644` (و مالکیت `0:0` در حالت root) می‌نویسد. اگر نوشتن کانفیگ پس از اعمال DNS شکست بخورد، تغییر DNS را برمی‌گرداند (Rollback) و با کد `10` خارج می‌شود.

### دستور `dns-on [--no-verify]`
۱. در صورت نیاز با `sudo` اجرا شده و قفل `flock` روی `/run/dnsctl.lock` می‌گیرد.
۲. مدیر DNS را تشخیص می‌دهد (در صورت نبود مدیر، کد `3`).
۳. فایل `/etc/dnsctl.conf` را می‌خواند (اگر فایل نباشد، قابل خواندن نباشد یا خراب باشد، از `cloudflare` با آدرس `1.1.1.1 1.0.0.1` استفاده می‌کند).
۴. سرورهای جدید را اعمال کرده و `verify_lookup` را اجرا می‌کند:
   - تا ۳ بار با مکث تدریجی (`0.2s` و `0.5s`) و تایم‌اوت `1s` تلاش می‌کند (مگر `--no-verify` داده شده باشد).
   - در سیستم واقعی با `resolvectl query` (برای `systemd-resolved`) یا `dig +time=1 +tries=1` (در صورت نصب بودن `dig`) و در غیر این صورت با `getent hosts` بررسی می‌کند.
   - در صورت خطای اعمال (کد `7`)، شکست تست (کد `8`) یا دریافت سیگنال `INT`/`TERM`/`HUP` (کد `9`)، به‌صورت دقیق به وضعیت قبلی برمی‌گردد.

### دستور `dns-off`
۱. دسترسی `sudo` و قفل `flock` می‌گیرد.
۲. اگر DNS سفارشی از قبل خاموش باشد، پیام می‌دهد و با کد `0` خارج می‌شود (Idempotent).
۳. تنظیمات `dnsctl` را از مدیر فعال حذف می‌کند (`resolvconf -d dnsctl`، یا حذف `/etc/NetworkManager/conf.d/99-dnsctl.conf` و reload، یا `resolvectl revert <iface>` و حذف `/run/dnsctl.resolved.state`).

### دستورات `dns-status` و `dnsctl presets`
- `dns-status`: نیازی به `root` یا قفل ندارد. ۴ خط نمایش می‌دهد: وضعیت (`on`/`off`)، سرورهای فعال، مدیر DNS (`openresolv` / `NetworkManager` / `systemd-resolved` / `unknown`) و نتیجه تست `getent hosts`.
- `dnsctl presets`: نیازی به `root` ندارد و presetهای `cloudflare`، `google` و `quad9` را همراه با IP آن‌ها چاپ می‌کند.

## ۳. متغیرهای محیطی و فلگ‌ها

</div>

| Name | Default | Purpose |
| --- | --- | --- |
| `DNSCTL_BIN_DIR` | `$HOME/.local/bin` | مسیر نصب و حذف برای `install.sh` و `uninstall.sh` |
| `DNSCTL_TEST_DOMAIN` | `example.com` | دامنه مورد استفاده برای تست اتصال DNS |
| `DNSCTL_ROOT` | *(empty)* | پیشوند مسیر ریشه برای تست ایزوله |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | آدرس پایه دانلود در اسکریپت `install` |
| `--no-verify` | *(off)* | رد کردن تست اتصال DNS در `dns-on` و `dns-set` |

<div dir="rtl">

## ۴. جدول فایل‌ها و پوشه‌های لمس‌شده

</div>

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `~/.local/bin` (`$DNSCTL_BIN_DIR`) | Create (if missing) | محل نگهداری باینری و symlinkها | هنگام اجرای `linux/install.sh` |
| `~/.local/bin/dnsctl` | Create / Overwrite (`0755`) / Delete | اسکریپت اجرایی اصلی | ایجاد در نصب؛ حذف در `uninstall.sh` |
| `~/.local/bin/dns-on`, `dns-off`, `dns-set`, `dns-status` | Create / Overwrite (symlink) / Delete | میانبرهای دستور | ایجاد در نصب؛ حذف در `uninstall.sh` |
| `/tmp/tmp.*` (`mktemp -d`) | Create / Delete | پوشه موقت دانلود در نصب از طریق `curl` | نصب ریموت؛ حذف خودکار در خروج اسکریپت |
| `/run/dnsctl.lock` | Create (`0600`) / Lock / Delete | جلوگیری از اجرای هم‌زمان دستورات | در هر دستور تغییردهنده؛ در `uninstall.sh` پاک می‌شود |
| `/etc/dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | ذخیره `SERVERS="..."` | نوشتن در `dns-set`؛ خواندن در `dns-on`؛ حذف در `uninstall.sh` |
| `/etc/dnsctl.conf.<XXXXXX>` | Create (`0644`) / Rename / Delete | فایل موقت نوشتن اتمی | هنگام `write_atomic`؛ جایگزین یا پاک می‌شود |
| `/etc/NetworkManager/conf.d/99-dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | فایل تنظیمات NetworkManager | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off` یا rollback |
| `/run/resolvconf/interfaces/dnsctl` | Create / Read / Delete (via `resolvconf`) | رکورد رابط `openresolv` | مدیریت‌شده توسط `resolvconf -a/-d dnsctl` |
| `/run/dnsctl.resolved.state` | Create / Read / Delete (`0644`) | ذخیره `INTERFACE` و `SERVERS` برای `systemd-resolved` | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off` یا rollback |
| `/etc/resolv.conf` | Read | خواندن `nameserver`های فعال در `dns-status` | هنگام اجرای `dns-status` |

<div dir="rtl">

## ۵. تغییرات سیستم‌عامل و نیازمندی دسترسی

- **نیازمند `root` / `sudo`**: دستورات `dns-on`، `dns-off`، `dns-set` (به‌صورت خودکار `sudo` می‌زنند) و `uninstall.sh` در صورت نیاز به حذف `/etc/dnsctl.conf`.
- **بدون نیاز به `root`**: نصب با `linux/install.sh` در `~/.local/bin`، دستور `dns-status`، `dnsctl presets` و `--help`.
- **سرویس‌ها و تنظیمات سیستم**: هیچ سرویس `systemd` یا daemon جدیدی ساخته نمی‌شود؛ تنها تنظیمات DNS از طریق مدیر موجود سیستم اعمال می‌شوند.
- **محیط Shell / `PATH`**: اسکریپت `linux/install.sh` فایل‌های shell (مثل `.bashrc`) را تغییر **نمی‌دهد** و تنها در صورت نبودن `~/.local/bin` در `PATH` یادآوری چاپ می‌کند.

## ۶. ماندگاری پس از ریبوت، پشتیبان‌گیری و بازگردانی دستی

- **تغییراتی که پس از ریبوت باقی نمی‌مانند**:
  - وضعیت `openresolv` در `/run/resolvconf/interfaces/dnsctl`
  - تنظیمات `systemd-resolved` (`resolvectl dns` و `/run/dnsctl.resolved.state`)
  - فایل قفل `/run/dnsctl.lock`
- **تغییراتی که پس از ریبوت باقی می‌مانند**:
  - فایل `/etc/dnsctl.conf` (فقط لیست سرورهای ذخیره‌شده را نگه می‌دارد و در بوت به‌صورت خودکار اعمال نمی‌شود).
  - فایل `/etc/NetworkManager/conf.d/99-dnsctl.conf` (در صورت استفاده از `NetworkManager`، تا زمان اجرای `dns-off` باقی می‌ماند).
- **پشتیبان‌گیری و بازگشت**: هنگام اجرا، سرورهای فعال قبلی `dnsctl` در حافظه ذخیره می‌شوند و در صورت خطا یا سیگنال بازگردانده می‌شوند. تنظیمات سایر اینترفیس‌ها یا فایل‌های دیگر NetworkManager دستکاری نمی‌شوند.
- **بازگردانی دستی** (در صورتی که `dns-off` قابل اجرا نباشد):
  - `openresolv`: اجرای `sudo resolvconf -d dnsctl`
  - `NetworkManager`: اجرای `sudo rm -f /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: اجرای `sudo resolvectl revert <iface> && sudo rm -f /run/dnsctl.resolved.state`

## ۷. عیب‌یابی (کدهای خطا)

</div>

| Exit Code | Error / Cause | Resolution |
| --- | --- | --- |
| `1` | `Unknown option...` / `Unknown command...` | بررسی دستور با `dnsctl --help` یا `<command> --help` |
| `2` | `Root privileges required and sudo is not installed.` | اجرا با کاربر `root` یا نصب `sudo` |
| `3` | `No supported DNS manager found...` | اطمینان از فعال بودن `openresolv`، `NetworkManager` یا `systemd-resolved` |
| `4` | `Invalid DNS IP address or unknown preset...` | استفاده از `cloudflare`/`google`/`quad9` یا IP معتبر (بدون نام دامنه یا صفر ابتدایی مثل `01.1.1.1`) |
| `5` | `No DNS servers specified...` | وارد کردن حداقل یک سرور یا preset برای `dns-set` |
| `6` | `Another dnsctl command is already running.` | صبر تا پایان اجرای هم‌زمان دیگر، یا بررسی `/run/dnsctl.lock` |
| `7` | `Failed to apply/restore DNS via <backend>` | بررسی وضعیت مدیر DNS (`nmcli general`، `resolvectl status` یا `resolvconf`) |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | عدم پاسخ‌دهی سرور جدید به `DNSCTL_TEST_DOMAIN`؛ بررسی اینترنت، تغییر `DNSCTL_TEST_DOMAIN` یا استفاده از `--no-verify` |
| `9` | `Interrupted by signal; previous DNS preserved.` | قطع شدن اجرا با سیگنال و بازگشت خودکار به وضعیت قبلی |
| `10` | `Failed to write config file` / خطای ساخت قفل | بررسی فضای دیسک و دسترسی نوشتن در `/etc` و `/run` |
