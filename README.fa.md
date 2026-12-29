<div dir="rtl">

[English](README.md) | **فارسی**

# dns

ابزاری مینیمال و شفاف، بدون وابستگی شخص ثالث برای مدیریت DNSهای شخصی و خصوصی در لینوکس؛ تمام تنظیمات در پوشه Home هر کاربر ذخیره می‌شود، هیچ فایل ماندگاری در `/etc` ساخته نمی‌شود، هر تغییر راستی‌آزمایی می‌شود و سیستم حذف کامل (محلی و از طریق `curl`) بازگشت کامل تغییرات را بررسی می‌کند.

![Platform](https://img.shields.io/badge/platform-Linux-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## ویژگی‌های کلیدی

- **دستور یکپارچه و ساده**: فقط یک دستور `dns` (`dns set`، `dns on`، `dns off`، `dns status`، `dns presets`، `dns profiles`، `dns recover`، `dns completion`، `dns uninstall`، `dns --version`، `dns help`) بدون هیچ symlink اضافه.
- **پروفایل‌های نام‌دار و تشخیص تغییر ناخواسته**: ذخیره چندین پروفایل (`dns set work 10.0.0.2`، `dns on work`، `dns profiles`، `dns profiles rm work`)، هشدار drift در `dns status` و تکمیل خودکار Bash در پوشه Home بدون ویرایش فایل‌های راه‌اندازی پوسته.
- **ذخیره‌سازی در Home و احترام به حریم خصوصی**: سرورهای شخصی شما در `~/.config/dns/config` (`0600`) ذخیره می‌شوند، هیچ فایل ماندگاری در `/etc` ایجاد نمی‌شود، هنگام خاموش بودن نیازی به `sudo` نیست و اگر هیچ DNS شخصی ست نشده باشد برنامه هرگز بی‌سروصدا به DNS عمومی وصل نمی‌شود.
- **ایمن همراه با بازگشت ژورنال‌دار**: پیش از هر تغییر، وضعیت قبلی را در یک ژورنال write-ahead ثبت می‌کند، هم پاسخ مستقیم سرورها و هم resolution مؤثر سیستم را بررسی می‌کند و در صورت خطای اعمال، خطای راستی‌آزمایی، خطای نوشتن یا سیگنال قطع (`SIGINT`/`SIGTERM`/`SIGHUP`) بازمی‌گردد و درستی بازگشت را هم بررسی می‌کند. اگر فرایند وسط تغییر کشته شود یا crash کند، دستور `dns recover` وضعیت قبلی ثبت‌شده را بازمی‌گرداند. دستور `dns off` راه فرار کاربر است: override خرابی که سرورهایش خوانا نیستند را هم حذف می‌کند و هشدار می‌دهد که چنین ورودی‌ای در rollback قابل بازگردانی نیست؛ ژورنال در دایرکتوری `/run/dnsctl` متعلق به root (مجوز `0700`، که قفل سیستمی هم همان‌جاست) قرار دارد و پس از ریبوت باقی نمی‌ماند (overrideهای گذرای NetworkManager و systemd-resolved هم آن‌وقت از بین می‌روند).
- **شفافیت کامل**: نصب، تغییر DNS و حذف نصب دقیقاً مسیر فایل‌ها، مدیر DNS، وضعیت قبل و بعد و نتیجه راستی‌آزمایی را نمایش می‌دهند.
- **حذف تک‌مرجع و راستی‌آزمایی‌شده**: فایل اجرایی `dns` تنها منبع منطق حذف در `dns uninstall`، `./uninstall`، `./linux/uninstall.sh` و حذف از راه دور (`curl | bash`) است—حتی اگر `~/.local/bin/dns` از قبل پاک شده باشد. از `--dry-run` پشتیبانی می‌کند، فایل‌های موقت را پاک می‌کند و اگر چیزی باقی بماند صادقانه گزارش می‌دهد.
- **دانلود از نسخه تگ‌شده**: نصب و حذف از راه دور به‌صورت پیش‌فرض از تگ انتشار (`v1.0.2`) و فقط با HTTPS دانلود می‌کنند (`DNS_BASE_URL` باید `https://` باشد)، با timeout، سقف حجم، بررسی syntax و نسخه مورد انتظار، و راستی‌آزمایی SHA-256 هرگاه انتشار `SHA256SUMS` داشته باشد (اگر manifest موجود باشد ولی ورودی لازم را نداشته باشد، عملیات متوقف می‌شود) (یا خودتان `DNS_EXPECTED_SHA256_DNS` / `DNS_EXPECTED_SHA256_INSTALL_SH` را تنظیم کنید). بررسی syntax/نسخه به‌تنهایی اصالت را ثابت نمی‌کند؛ تا وقتی checksum امضاشده نباشد، HTTPS و تگ پین‌شده مبنای اعتمادند. دانلود ناموفق یا ناقص هیچ تغییری روی سیستم اعمال نمی‌کند.
- **بدون وابستگی شخص ثالث**: فقط Bash و ابزارهای استاندارد لینوکس (بخش پیش‌نیازها). نصب‌کننده تراکنشی است (staging، راستی‌آزمایی و rollback در صورت خطا)، آرگومان ناشناخته، باینری بیگانه و downgrade را رد می‌کند، از `--dry-run` / `--force` / `--no-completion` پشتیبانی می‌کند و یک install manifest ثبت می‌کند تا حذف نصب، محل‌های نصب سفارشی را پیدا کند.

## پیش‌نیازها

- **فقط لینوکس**: Bash نسخه ۴ به بالا، `flock`، `timeout`، `getent`، `sudo` (فقط برای تغییر DNS سیستم)، `curl` (فقط برای نصب/حذف از راه دور) و یکی از مدیران `openresolv` (`resolvconf`)، `NetworkManager` (`nmcli`) یا `systemd-resolved` (`resolvectl`).

## نصب سریع

**نصب از راه دور** (تگ انتشار `v1.0.2`):

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install | bash
```

**روش امن‌تر (ابتدا دانلود و بررسی کنید)**:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install -o install && less install && bash install
```

**نصب از مخزن محلی**:

```bash
./install
```

## استفاده پایه

```bash
dns set 10.0.0.2 10.0.0.3   # save default DNS servers in ~/.config/dns/config (no sudo when off)
dns set work cloudflare     # save a named profile
dns on                      # enable default DNS (refuses until you run dns set)
dns on work                 # enable a named profile
dns profiles                # list saved profiles (remove with: dns profiles rm work)
dns status                  # show state, servers, config, manager, lookup, and drift warnings
dns status --fast           # show status immediately without running a lookup probe
dns off                     # disable custom DNS and restore original system DNS
dns presets                 # list optional built-in presets (cloudflare, google, quad9)
dns --version               # print installed version (v1.0.2)
```

در شبکه‌های خصوصی یا آفلاین که دامنه `example.com` حل نمی‌شود، می‌توانید `--no-verify` را به `dns on` / `dns set` بدهید یا `DNS_TEST_DOMAIN` را تنظیم کنید. همه زیردستورها از `-h` / `--help` پشتیبانی می‌کنند.

## حذف کامل برنامه

تغییرات فعال DNS را فوراً بازمی‌گرداند (حتی اگر `~/.local/bin/dns` از قبل پاک شده باشد)، تمام فایل‌های `dns` و فایل‌های موقت را حذف می‌کند، پوشه `~/.config/dns` را فقط در صورت خالی بودن برمی‌دارد و در پایان نبود هرگونه باقی‌مانده را راستی‌آزمایی می‌کند.

**حذف از راه دور** (تگ انتشار `v1.0.2`):

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/uninstall | bash
```

**پیش‌نمایش حذف از راه دور بدون اعمال تغییر**:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/uninstall | bash -s -- --dry-run
```

**حذف از طریق دستور نصب‌شده یا مخزن محلی**:

```bash
dns uninstall               # or: dns uninstall --dry-run
./uninstall                 # or: ./uninstall --dry-run
./linux/uninstall.sh        # or: ./linux/uninstall.sh --dry-run
```

## نکته امنیتی

فایل اجرایی `dns` در پوشه Home شما (`~/.local/bin/dns`) نصب می‌شود و برای تغییر DNS سیستم، از مسیر canonical خودش با `sudo` اجرا می‌شود. **محدودیت امنیتی**: هر برنامه‌ای که با دسترسی کاربر شما اجرا شود می‌تواند فایل‌های پوشه Home از جمله `~/.local/bin/dns` را تغییر دهد و در اجرای بعدی با دسترسی `sudo` اجرا شود. **هرگز به این اسکریپت دسترسی sudo بدون رمز (NOPASSWD) ندهید.** overrideهای مسیر مثل `DNS_ROOT` برای عملیات privileged نادیده گرفته می‌شوند (فقط برای تست‌ها و پشت `DNS_TEST_MODE=1` هستند). جداکردن یک helper کوچکِ متعلق به root کار آینده است.

## مستندات کامل

پیش از استفاده، جزئیات فنی کامل شامل تمام فایل‌های لمس‌شده، تغییرات سیستم‌عامل، قوانین سطح دسترسی، ماندگاری پس از ریبوت، کدهای خروج و دستورات بازگردانی دستی را ببینید:

- [راهنمای کامل لینوکس](docs/linux.fa.md) ([Linux Detailed Guide](docs/linux.md))

## مجوز

منتشرشده تحت [مجوز MIT](LICENSE).

</div>
