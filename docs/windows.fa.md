[English](windows.md) | **فارسی** | [← بازگشت به README](../README.fa.md)

<div dir="rtl">

# dnsctl — راهنمای کامل ویندوز ۱۱

این سند رفتار دقیق `dnsctl` در ویندوز ۱۱ را کاملاً منطبق بر کدهای `install`، `windows/install.ps1`، `windows/uninstall.ps1`، `windows/wrappers/dnsctl.cmd` و `windows/bin/dnsctl.ps1` توضیح می‌دهد.

## ۱. اجزای برنامه

</div>

| Component | Role |
| --- | --- |
| `install` | اسکریپت نصب یکپارچه: در CMD/PowerShell یا Git Bash (`MINGW*`/`MSYS*`/`CYGWIN*`)، اسکریپت `windows/install.ps1` را به‌صورت محلی یا از اینترنت اجرا می‌کند. |
| `windows/install.ps1` | فایل‌های `dnsctl.ps1`، `uninstall.ps1` و `dnsctl.cmd` را در `%LocalAppData%\dnsctl` کپی می‌کند، میانبرهای `dns-on.cmd`، `dns-off.cmd`، `dns-set.cmd` و `dns-status.cmd` را می‌سازد و مسیر `%LocalAppData%\dnsctl\bin` را به `PATH` کاربر اضافه می‌کند. |
| `windows/wrappers/dnsctl.cmd` | فایل `.cmd` سبک برای اجرای `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0dnsctl.ps1" %*`. |
| `windows/bin/dnsctl.ps1` | اسکریپت اصلی PowerShell (`$ErrorActionPreference = 'Stop'`). مدیریت UAC، قفل `Global\dnsctl.lock`، انتخاب آداپتور فعال، snapshot/restore مجزای IPv4/IPv6 و تست DNS را انجام می‌دهد. |
| `windows/uninstall.ps1` | در صورت وجود `state.json` ابتدا `dnsctl.ps1 off` را اجرا می‌کند، مسیر را از `PATH` کاربر برمی‌دارد و پوشه‌های `%LocalAppData%\dnsctl` و `%ProgramData%\dnsctl` را پاک می‌کند. |

<div dir="rtl">

## ۲. عملکرد گام‌به‌گام

### نصب و به‌روزرسانی
۱. پوشه `%LocalAppData%\dnsctl\bin` (یا `$env:DNSCTL_INSTALL_DIR\bin`) ساخته می‌شود.
۲. فایل‌های `dnsctl.ps1`، `uninstall.ps1`، `dnsctl.cmd` و میانبرهای `dns-on.cmd`، `dns-off.cmd`، `dns-set.cmd` و `dns-status.cmd` در آن قرار می‌گیرند.
۳. مسیر `%LocalAppData%\dnsctl\bin` به متغیر `Path` کاربر (`HKCU\Environment\Path`) اضافه می‌شود (مگر `DNSCTL_SKIP_PATH=1`).
۴. برای **به‌روزرسانی**، اجرای دوباره `windows\install.ps1` اسکریپت‌ها را به‌روزرسانی می‌کند و فایل‌های `config.json` و `state.json` را دست‌نخورده نگه می‌دارد.

### انتخاب آداپتور فعال (`Get-ActiveAdapter`)
۱. مسیر پیش‌فرض `0.0.0.0/0` (و در نبود آن `::/0`) را با `Get-NetRoute` می‌گیرد.
۲. به آداپتورهایی فیلتر می‌کند که وضعیت آن‌ها `Up` باشد (`Get-NetAdapter`).
۳. آداپتوری را انتخاب می‌کند که کمترین مقدار `RouteMetric + InterfaceMetric` را دارد.

### دستور `dns-set [--no-verify] <server|preset> [server...]`
۱. اگر دسترسی Administrator نباشد پنجره UAC (`Invoke-Elevated`) را باز می‌کند و قفل `Global\dnsctl.lock` را می‌گیرد.
۲. ورودی را اعتبارسنجی می‌کند (`cloudflare`، `google`، `quad9` یا IPv4/IPv6 معتبر).
۳. فایل `%ProgramData%\dnsctl\state.json` را بررسی می‌کند:
   - اگر **فعال** باشد: سرورهای جدید را اعمال کرده، با `Resolve-DnsName` تست می‌کند (مگر `--no-verify`) و `state.json` را به‌روز می‌کند. در صورت خطا به حالت قبلی برمی‌گردد.
   - اگر **غیرفعال** باشد: آداپتور را تغییر نمی‌دهد.
۴. تنظیمات `{ "servers": [...] }` را به‌صورت اتمی در `%ProgramData%\dnsctl\config.json` ذخیره می‌کند.

### دستور `dns-on [--no-verify]`
۱. دسترسی Administrator (در صورت نیاز با UAC) و قفل `Global\dnsctl.lock` را می‌گیرد.
۲. فایل `config.json` را می‌خواند (در نبود یا خرابی، از `cloudflare` یعنی `1.1.1.1` و `1.0.0.1` استفاده می‌کند).
۳. وضعیت قبلی IPv4 و IPv6 را (`Get-AdapterDnsSnapshot`) از رجیستری TCP/IP ویندوز ذخیره می‌کند.
۴. سرورها را با `Set-DnsClientServerAddress` اعمال می‌کند (اگر فقط IPv4 یا فقط IPv6 داده شده باشد، ابتدا با `-ResetServerAddresses` خانواده دیگر را پاک می‌کند تا DNS قدیمی نشت نکند) و کش DNS را با `Clear-DnsClientCache` خالی می‌کند.
۵. تا ۳ بار با مکث تدریجی (`200ms` و `500ms`) دستور `Resolve-DnsName -Name $TestDomain -DnsOnly` را اجرا می‌کند (مگر `--no-verify`).
۶. فایل `state.json` را به‌صورت اتمی می‌نویسد (در صورت خطا، تغییرات آداپتور را برمی‌گرداند).

### دستور `dns-off`
۱. دسترسی Administrator و قفل `Global\dnsctl.lock` را می‌گیرد.
۲. اگر `state.json` نباشد، پیام می‌دهد و با کد `0` خارج می‌شود.
۳. تابع `Restore-AdapterDns` را اجرا می‌کند: اگر هر یک از `prior_ipv4` یا `prior_ipv6` در حالت `dhcp` بوده باشد ابتدا `-ResetServerAddresses` را صدا می‌زند و سپس تنظیمات `static` هر خانواده را بازمی‌گرداند، کش DNS را پاک می‌کند و `state.json` را حذف می‌کند.

### دستورات `dns-status` و `dnsctl presets`
- `dns-status`: نیازی به Administrator یا Mutex ندارد. ۴ خط چاپ می‌کند: وضعیت (`on`/`off`)، سرورها، مدیر (`Windows-DnsClient` یا `unknown`) و نتیجه تست `Lookup`.
- `dnsctl presets`: نیازی به Administrator ندارد و لیست presetها را نمایش می‌دهد.

## ۳. متغیرهای محیطی و فلگ‌ها

</div>

| Name | Default | Purpose |
| --- | --- | --- |
| `DNSCTL_INSTALL_DIR` | `%LocalAppData%\dnsctl` | مسیر نصب و حذف برنامه |
| `DNSCTL_DATA_DIR` | `%ProgramData%\dnsctl` | مسیر ذخیره `config.json` و `state.json` |
| `DNSCTL_TEST_DOMAIN` | `example.com` | دامنه تست اتصال DNS |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | آدرس پایه دانلود در `install.ps1` |
| `DNSCTL_SKIP_PATH` | *(unset)* | مقدار `1` تغییر `PATH` کاربر را غیرفعال می‌کند |
| `DNSCTL_SKIP_ELEVATION` | *(unset)* | مقدار `1` پنجره UAC را غیرفعال می‌کند (برای تست) |
| `--no-verify` | *(off)* | رد کردن تست `Resolve-DnsName` در `dns-on` و `dns-set` |

<div dir="rtl">

## ۴. جدول فایل‌ها، پوشه‌ها و کلیدهای رجیستری لمس‌شده

</div>

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `%LocalAppData%\dnsctl\bin\` | Create / Delete | محل نگهداری `dnsctl.ps1` و فایل‌های `.cmd` | ایجاد در `install.ps1`؛ حذف در `uninstall.ps1` |
| `%LocalAppData%\dnsctl\uninstall.ps1` | Create / Delete | اسکریپت حذف برنامه | ایجاد در `install.ps1`؛ حذف در `uninstall.ps1` |
| `%ProgramData%\dnsctl\config.json` | Create / Read / Overwrite / Delete | ذخیره سرورهای منتخب کاربر | نوشتن در `dns-set`؛ خواندن در `dns-on`؛ حذف در `uninstall.ps1` |
| `%ProgramData%\dnsctl\state.json` | Create / Read / Delete | ذخیره وضعیت فعال و snapshot قبلی IPv4/IPv6 | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off` یا `uninstall.ps1` |
| `%ProgramData%\dnsctl\*.tmp.<guid>` | Create / Rename / Delete | فایل موقت نوشتن اتمی JSON | هنگام `Write-JsonAtomic` |
| `%TEMP%\dnsctl-out-*.txt`, `dnsctl-err-*.txt`, `dnsctl-code-*.txt` | Create / Read / Delete | انتقال خروجی stdout/stderr و کد خروج هنگام UAC | هنگام `Invoke-Elevated`؛ پاک‌سازی در `finally` |
| `HKCU\Environment\Path` | Read / Modify | افزودن یا حذف `%LocalAppData%\dnsctl\bin` از `PATH` کاربر | هنگام `install.ps1` / `uninstall.ps1` |
| `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip[6]\Parameters\Interfaces\<GUID>` | Read (و تغییر غیرمستقیم توسط `Set-DnsClientServerAddress`) | خواندن `NameServer` برای تشخیص DHCP در برابر Static | هنگام `Get-AdapterDnsSnapshot` در `dns-on` |

<div dir="rtl">

## ۵. تغییرات سیستم‌عامل و نیازمندی دسترسی

- **نیازمند Administrator (UAC)**: دستورات `dns-on`، `dns-off` و `dns-set` (به‌صورت خودکار پنجره UAC را با `-EncodedCommand` باز می‌کنند).
- **بدون نیاز به Administrator**: نصب با `install.ps1` (در پروفایل کاربر)، `dns-status`، `dnsctl presets` و `--help`.
- **سرویس‌ها و کش**: هیچ سرویس ویندوزی نصب نمی‌شود؛ در اعمال و بازگردانی، `Clear-DnsClientCache` اجرا می‌شود.
- **Mutex**: از `Global\dnsctl.lock` برای جلوگیری از اجرای هم‌زمان استفاده می‌کند.

## ۶. ماندگاری پس از ریبوت، پشتیبان‌گیری و بازگردانی دستی

- **تغییراتی که پس از ریبوت باقی می‌مانند**:
  - تنظیمات DNS آداپتور ویندوز (اعمال‌شده با `Set-DnsClientServerAddress`) پس از ریبوت نیز باقی می‌مانند تا زمانی که `dns-off` اجرا شود.
  - فایل‌های `config.json` و `state.json` در `%ProgramData%\dnsctl` باقی می‌مانند تا پس از ری‌استارت هم بتوانید با `dns-off` به تنظیمات دقیق قبلی برگردید.
- **نکته دسترسی در حذف برنامه**: اسکریپت `windows/uninstall.ps1` پس از اجرای `dnsctl.ps1 off` اقدام به حذف `%ProgramData%\dnsctl` می‌کند و در صورت نبود دسترسی کافی یا لغو UAC، به‌جای سکوت، هشدار واضحی در خروجی خطا نمایش می‌دهد تا پوشه را از ترمینال Administrator پاک کنید.
- **بازگردانی دستی** (در صورت عدم امکان اجرای `dns-off`):
  ۱. از مسیر **Settings → Network & internet → <Adapter> → DNS server assignment → Edit** حالت را به **Automatic (DHCP)** یا IP قبلی برگردانید (یا در PowerShell با دسترسی Admin دستور `Set-DnsClientServerAddress -InterfaceIndex <idx> -ResetServerAddresses` را اجرا کنید).
  ۲. فایل `%ProgramData%\dnsctl\state.json` را پاک کنید.

## ۷. عیب‌یابی (کدهای خطا)

</div>

| Exit Code | Error / Cause | Resolution |
| --- | --- | --- |
| `1` | `Unknown option...` / `Unknown command...` | بررسی دستور با `dnsctl --help` |
| `2` | `Administrator privileges required (UAC cancelled or unavailable).` | تأیید پنجره UAC یا اجرا در ترمینال Administrator |
| `3` | `No active network adapter with a default route found.` | اطمینان از اتصال شبکه (`Status -eq 'Up'`) و داشتن Default Gateway |
| `4` | `Invalid DNS IP address or unknown preset...` | استفاده از `cloudflare`/`google`/`quad9` یا IPv4/IPv6 معتبر |
| `5` | `No DNS servers specified...` | وارد کردن حداقل یک سرور یا preset در `dns-set` |
| `6` | `Another dnsctl command is already running.` | صبر تا پایان اجرای هم‌زمان دیگر (`Global\dnsctl.lock`) |
| `7` | `Failed to apply/restore DNS via Windows-DnsClient` | بررسی وجود آداپتور و دسترسی Administrator |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | عدم پاسخ‌دهی DNS جدید به `DNSCTL_TEST_DOMAIN`؛ بررسی اتصال، تغییر `DNSCTL_TEST_DOMAIN` یا استفاده از `--no-verify` |
| `10` | `Failed to write config/state file` | بررسی فضای دیسک و دسترسی نوشتن در `%ProgramData%\dnsctl` |
