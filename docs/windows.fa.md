<div dir="rtl">

[English](windows.md) | **فارسی** | [بازگشت به README](../README.fa.md)

# dnsctl — راهنمای کامل ویندوز ۱۱

این مستند رفتار دقیق `dnsctl` را در ویندوز ۱۱ مستقیماً بر اساس کدهای `install`، `windows/install.ps1`، `windows/uninstall.ps1`، `windows/wrappers/dnsctl.cmd` و `windows/bin/dnsctl.ps1` توضیح می‌دهد.

## ۱. اجزای برنامه

| بخش | نقش |
| --- | --- |
| `install` | راه‌انداز چندسکویی: در Command Prompt/PowerShell (از طریق `curl.exe ... -o "%TEMP%\dnsctl-install.cmd"`) یا Git Bash، اسکریپت محلی `windows/install.ps1` را اجرا می‌کند یا آن را از اینترنت دانلود و با `powershell.exe` اجرا می‌کند. |
| `windows/install.ps1` | فایل‌های `dnsctl.ps1`، `uninstall.ps1` و `dnsctl.cmd` را در `%LocalAppData%\dnsctl` کپی می‌کند، فایل‌های `dns-on.cmd`، `dns-off.cmd`، `dns-set.cmd` و `dns-status.cmd` را می‌سازد و `%LocalAppData%\dnsctl\bin` را به `PATH` کاربر اضافه می‌کند. |
| `windows/wrappers/dnsctl.cmd` | راه‌انداز سبک `.cmd` که `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0dnsctl.ps1" %*` را اجرا می‌کند. |
| `windows/bin/dnsctl.ps1` | اسکریپت اصلی PowerShell (`$ErrorActionPreference = 'Stop'`). ارتقای سطح دسترسی UAC، قفل `Global\dnsctl.lock` Mutex، انتخاب آداپتور مسیر پیش‌فرض، ثبت و بازگردانی مجزای IPv4/IPv6 (`Set-AdapterDnsState`) و راستی‌آزمایی DNS را انجام می‌دهد. |
| `windows/uninstall.ps1` | در صورت وجود `state.json` ابتدا `dnsctl.ps1 off` را اجرا می‌کند، `%LocalAppData%\dnsctl\bin` را از `PATH` کاربر حذف می‌کند و پوشه‌های `%LocalAppData%\dnsctl` و `%ProgramData%\dnsctl` را پاک می‌کند. |

## ۲. رفتار گام‌به‌گام

### نصب و به‌روزرسانی
۱. پوشه `%LocalAppData%\dnsctl\bin` (یا `$env:DNSCTL_INSTALL_DIR\bin`) را می‌سازد.
۲. فایل‌های `dnsctl.ps1`، `uninstall.ps1` و `dnsctl.cmd` را نصب و فایل‌های `dns-on.cmd`، `dns-off.cmd`، `dns-set.cmd` و `dns-status.cmd` را تولید می‌کند.
۳. مسیر `%LocalAppData%\dnsctl\bin` را به متغیر محیطی `Path` کاربر (`HKCU\Environment\Path`) اضافه می‌کند (مگر `DNSCTL_SKIP_PATH=1` باشد).
۴. به‌روزرسانی مشابه نصب مجدد است: اجرای دوباره `windows\install.ps1` اسکریپت‌ها را جایگزین می‌کند بدون آن‌که `%ProgramData%\dnsctl\config.json` یا `state.json` تغییر کنند.

### انتخاب آداپتور فعال (`Get-ActiveAdapter`)
۱. مسیر پیش‌فرض `0.0.0.0/0` را با `Get-NetRoute` می‌خواند (در نبود IPv4 به `'::/0'` برمی‌گردد).
۲. به آداپتورهایی با `Status -eq 'Up'` محدود می‌کند.
۳. آداپتوری با کمترین `RouteMetric + InterfaceMetric` را برمی‌گزیند (`Select-Object -First 1`).

### `dns-set [--no-verify] <server|preset> [server...]`
۱. در صورت نداشتن دسترسی Administrator (و نبود `DNSCTL_SKIP_ELEVATION=1`) پنجره UAC را باز می‌کند و قفل `Global\dnsctl.lock` Mutex را می‌گیرد.
۲. ورودی‌ها را اعتبارسنجی می‌کند: یک نام پیش‌تنظیم (`cloudflare`، `google`، `quad9`) یا نشانی‌های معتبر IPv4/IPv6.
۳. فایل `%ProgramData%\dnsctl\state.json` را بررسی می‌کند:
   - اگر **روشن** باشد: سرورهای جدید را با `Set-AdapterDnsState` اعمال و راستی‌آزمایی می‌کند (مگر با `--no-verify`) و `state.json` را به‌روز می‌کند. در صورت خطا به `applied_servers` یا `prior_ipv4`/`prior_ipv6` برمی‌گردد (و اگر هنگام تغییر آداپتور، آداپتور جدید ناموفق شود، `state.json` را پاک می‌کند).
   - اگر **خاموش** باشد: تغییری روی آداپتور اعمال نمی‌کند.
۴. فایل `{ "servers": [...] }` را به‌صورت اتمیک در `%ProgramData%\dnsctl\config.json` می‌نویسد. در صورت خطای نوشتن پس از اعمال DNS، بازگشت خودکار اجرا و با کد `10` خارج می‌شود.

### `dns-on [--no-verify]`
۱. هرگونه آرگومان موضعی (مانند IP) را با کد `1` رد کرده و یادآوری می‌کند ابتدا `dns-set` را اجرا کنید.
۲. در صورت نیاز با UAC دسترسی می‌گیرد و قفل `Global\dnsctl.lock` Mutex را می‌گیرد.
۳. فایل `%ProgramData%\dnsctl\config.json` را می‌خواند (در نبود یا خرابی فایل، از `cloudflare`: `1.1.1.1`, `1.0.0.1` استفاده می‌کند).
۴. اگر `state.json` مربوط به آداپتور دیگری غیر از آداپتور فعال فعلی باشد، ابتدا آداپتور قبلی را بازگردانی می‌کند.
۵. وضعیت قبلی IPv4 و IPv6 را (`Get-AdapterDnsSnapshot`) از کلیدهای رجیستری TCP/IP (`Tcpip` و `Tcpip6` مقدار `NameServer` و در صورت نیاز `Get-DnsClientServerAddress`) ذخیره می‌کند.
۶. سرورها را با `Set-AdapterDnsState` اعمال کرده (در صورت تک‌خانواده بودن، ابتدا `-ResetServerAddresses` اجرا می‌شود تا تنظیمات قدیمی خانواده دیگر باقی نماند) و `Clear-DnsClientCache` را فراخوانی می‌کند.
۷. تا ۳ بار (`200ms` و `500ms` مکث) از طریق `Resolve-DnsName -Name $TestDomain -DnsOnly` بررسی می‌کند (مگر `--no-verify` داده شده باشد).
۸. فایل `state.json` را به‌صورت اتمیک می‌نویسد (در صورت خطای نوشتن یا خطای lookup، DNS آداپتور بازگردانی و در صورت شکست تغییر آداپتور، `state.json` پاک می‌شود).

### `dns-off`
۱. در صورت نیاز با UAC دسترسی و قفل `Global\dnsctl.lock` Mutex را می‌گیرد.
۲. فایل `state.json` را می‌خواند. اگر غیرفعال باشد، پیام `Custom DNS is already off` چاپ و با کد `0` خارج می‌شود.
۳. با فراخوانی `Set-AdapterDnsState`، اگر هر یک از `prior_ipv4` یا `prior_ipv6` در حالت `dhcp` بوده باشد ابتدا `-ResetServerAddresses` را اجرا، سپس سرورهای `static` قبلی را بازگردانی و کش DNS را پاک می‌کند.
۴. فایل `%ProgramData%\dnsctl\state.json` را حذف می‌کند.

### `dns-status [--fast]` و `dnsctl presets`
- `dns-status [--fast]`: نیازی به Administrator یا Mutex ندارد و ۵ خط چاپ می‌کند:
  ۱. `Custom DNS` (`on` / `off`)
  ۲. `Servers` (از `state.json` یا `Get-DnsClientServerAddress`، یا `none`)
  ۳. `Saved` (از `config.json` یا `none`)
  ۴. `Manager` (`Windows-DnsClient` یا `unknown`)
  ۵. `Lookup` (`ok` / `failed` با مهلت محدود به `1000ms` از طریق `[System.Net.Dns]::GetHostAddressesAsync`، یا `skipped` در صورت استفاده از `--fast`)
- `dnsctl presets`: نیازی به Administrator ندارد و `cloudflare`، `google` و `quad9` را نمایش می‌دهد.

## ۳. متغیرهای محیطی و گزینه‌ها

| نام | پیش‌فرض | کاربرد |
| --- | --- | --- |
| `DNSCTL_INSTALL_DIR` | `%LocalAppData%\dnsctl` | مسیر نصب/حذف برنامه |
| `DNSCTL_DATA_DIR` | `%ProgramData%\dnsctl` | پوشه نگهداری `config.json` و `state.json` |
| `DNSCTL_TEST_DOMAIN` | `example.com` | دامنه مورد استفاده برای تست lookup |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | نشانی پایه برای دانلود از راه دور `install.ps1` |
| `DNSCTL_SKIP_PATH` | *(تنظیم‌نشده)* | مقدار `1` از تغییر `PATH` کاربر جلوگیری می‌کند |
| `DNSCTL_SKIP_ELEVATION` | *(تنظیم‌نشده)* | مقدار `1` ارتقای UAC را رد می‌کند (برای تست‌ها) |
| `--no-verify` | *(غیرفعال)* | رد کردن بررسی lookup در `dns-on` و `dns-set` |
| `--fast` | *(غیرفعال)* | رد کردن تست `1000ms` در `dns-status` (`Lookup     : skipped`) |

## ۴. فایل‌ها، پوشه‌ها و کلیدهای رجیستری لمس‌شده

| مسیر | عملیات | کاربرد | زمان انجام |
| --- | --- | --- | --- |
| `%LocalAppData%\dnsctl\bin\` | ایجاد / حذف | نگهداری `dnsctl.ps1` و فایل‌های `.cmd` | ایجاد در `install.ps1`؛ حذف در `uninstall.ps1` |
| `%LocalAppData%\dnsctl\uninstall.ps1` | ایجاد / حذف | اسکریپت حذف نصب | ایجاد در `install.ps1`؛ حذف در `uninstall.ps1` |
| `%ProgramData%\dnsctl\config.json` | ایجاد / خواندن / بازنویسی / حذف | ذخیره `{ "servers": [...] }` | نوشتن در `dns-set`؛ خواندن در `dns-on` و `dns-status`؛ حذف در `uninstall.ps1` |
| `%ProgramData%\dnsctl\state.json` | ایجاد / خواندن / حذف | نگهداری وضعیت فعال + پشتیبان `prior_ipv4` / `prior_ipv6` | ایجاد در `dns-on`/`dns-set`؛ حذف در `dns-off`، خطای تغییر آداپتور یا `uninstall.ps1` |
| `%ProgramData%\dnsctl\*.tmp.<guid>` | ایجاد / تغییر نام / حذف | فایل موقت نوشتن اتمیک JSON | حین `Write-JsonAtomic` |
| `%TEMP%\dnsctl-out-*.txt`, `dnsctl-err-*.txt`, `dnsctl-code-*.txt` | ایجاد / خواندن / حذف | انتقال stdout، stderr و exit code از فرایند UAC | حین `Invoke-Elevated`؛ حذف در `finally` |
| `HKCU\Environment\Path` | خواندن / تغییر | افزودن یا حذف `%LocalAppData%\dnsctl\bin` در `PATH` کاربر | `install.ps1` و `uninstall.ps1` |
| `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip[6]\Parameters\Interfaces\<GUID>` | خواندن (تغییر غیرمستقیم توسط `Set-DnsClientServerAddress`) | تشخیص DHCP یا استاتیک بودن DNS پیشین | `Get-AdapterDnsSnapshot` در `dns-on` |

## ۵. تغییرات سیستم‌عامل و سطح دسترسی

- **نیازمند Administrator / UAC**: دستورات `dns-on`، `dns-off` و `dns-set` (به‌طور خودکار با `Start-Process -Verb RunAs -EncodedCommand` درخواست دسترسی می‌دهند).
- **بدون نیاز به Administrator**: `install.ps1` (نصب در سطح کاربر در `%LocalAppData%` و `PATH` کاربر)، `dns-status`، `dnsctl presets` و `--help`.
- **سرویس‌ها و کش**: هیچ سرویس ویندوزی نصب نمی‌شود. هنگام اعمال و بازگردانی، `Clear-DnsClientCache` اجرا می‌شود.
- **Mutex**: در دستورات تغییردهنده، قفل `Global\dnsctl.lock` گرفته می‌شود.

## ۶. ماندگاری پس از ریبوت، پشتیبان‌گیری و بازگردانی دستی

- **پس از ریبوت ماندگار هستند**:
  - تنظیمات DNS آداپتور که با `Set-DnsClientServerAddress` اعمال شده تا زمان اجرای `dns-off` باقی می‌مانند.
  - فایل‌های `%ProgramData%\dnsctl\config.json` و `state.json` باقی می‌مانند تا `dns-off` پس از ری‌استارت هم بتواند تنظیمات قبلی را بازگرداند.
- **حذف خودکار نیازمند دسترسی بالا**: `windows/uninstall.ps1` تلاش می‌کند `dnsctl.ps1 off` را اجرا و `%ProgramData%\dnsctl` را حذف کند. اگر UAC لغو شود یا دسترسی کافی نباشد، هشداری در stderr چاپ می‌کند تا `%ProgramData%\dnsctl` را به‌صورت دستی از یک ترمینال Administrator پاک کنید.
- **بازگردانی دستی** (اگر `dns-off` قابل اجرا نباشد):
  ۱. در **Settings → Network & internet → <Adapter> → DNS server assignment → Edit** مقدار را به **Automatic (DHCP)** یا IPهای استاتیک قبلی برگردانید (یا در PowerShell با دسترسی Administrator دستور `Set-DnsClientServerAddress -InterfaceIndex <idx> -ResetServerAddresses` را اجرا کنید).
  ۲. فایل `%ProgramData%\dnsctl\state.json` را پاک کنید.

## ۷. عیب‌یابی (کدهای خروج)

| کد خروج | پیام خطا / علت | راه‌حل |
| --- | --- | --- |
| `1` | `Unknown option...` یا `Unknown command...` | نحو دستور را با `dnsctl --help` بررسی کنید (سرورها را به `dns-set` بدهید، نه `dns-on`). |
| `2` | `Administrator privileges required (UAC cancelled or unavailable).` | پنجره UAC را تایید کنید یا از ترمینال Administrator اجرا نمایید. |
| `3` | `No active network adapter with a default route found.` | مطمئن شوید Wi-Fi یا Ethernet متصل (`Status -eq 'Up'`) و دارای مسیر پیش‌فرض است. |
| `4` | `Invalid DNS IP address or unknown preset...` | از `cloudflare`، `google`، `quad9` یا IPv4/IPv6 معتبر استفاده کنید. |
| `5` | `No DNS servers specified...` | دست‌کم یک پیش‌تنظیم یا نشانی IP به `dns-set` بدهید. |
| `6` | `Another dnsctl command is already running.` | منتظر پایان پردازش هم‌زمان دارای قفل `Global\dnsctl.lock` بمانید. |
| `7` | `Failed to apply/restore DNS via Windows-DnsClient` | وجود آداپتور و دسترسی Administrator را بررسی کنید. |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | سرورهای هدف نتوانستند `DNSCTL_TEST_DOMAIN` را حل کنند. اتصال را بررسی کنید، `DNSCTL_TEST_DOMAIN` را تغییر دهید یا `--no-verify` بزنید. |
| `10` | `Failed to write config/state file` | دسترسی و فضای دیسک در `%ProgramData%\dnsctl` را بررسی کنید. |

</div>
