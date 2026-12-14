# تصمیم‌های معماری و فنی

- نسخه: 0.1
- تاریخ بررسی: ۱۴ دسامبر ۲۰۲۶
- وضعیت: تصمیم‌های پایه برای Proof of Concept؛ پیش از تثبیت معماری باید آزمون فنی انجام شود.

## ۱. اصول معماری

- دو کلاینت اصلی Android و Windows Desktop.
- منطق نگهداری، محاسبات KPI و قواعد اعتبارسنجی نباید در رابط کاربری تکرار و از هم واگرا شوند.
- سرور مرکزی منبع حقیقت داده مشترک است؛ کلاینت‌ها cache و عملیات مجاز آفلاین دارند.
- استقرار On-premise و Hosted باید در معماری در نظر گرفته شود.
- مشتریان/tenants باید از نظر داده و دسترسی جداسازی مطمئن داشته باشند.
- API نسخه‌بندی، مستند و قابل تست باشد.
- خروجی و انتقال داده مشتری ممکن باشد؛ قفل‌شدن اطلاعات در قالب اختصاصی ممنوع.
- از Modular Monolith برای شروع استفاده شود؛ microservices فقط با دلیل مقیاس/تیم/عملیات وارد شوند.

## ۲. فناوری‌های پیشنهادی

| لایه | گزینه پایه | دلیل | ریسک/آزمون لازم |
|---|---|---|---|
| کلاینت Android و Windows | Flutter/Dart | یک کد رابط کاربری برای دو پلتفرم اصلی؛ پشتیبانی رسمی Android و Windows | آزمون چاپ، فایل، دوربین، اسکن، اعلان، دسترس‌پذیری و بسته‌بندی Windows |
| Backend API | ASP.NET Core روی .NET 10 LTS | پشتیبانی بلندمدت و اکوسیستم سازمانی/Windows/Linux | تست عملکرد، نصب On-premise، به‌روزرسانی و patch |
| دیتابیس مرکزی | PostgreSQL 18 | نسخه بالغ‌تر از major تازه‌منتشرشده؛ پشتیبانی رسمی تا ۲۰۳۰ | ارزیابی migration، backup/restore، concurrency و مقیاس |
| ذخیره‌سازی محلی | SQLite از طریق لایه repository | کار آفلاین در موبایل و Windows | رمزنگاری at-rest، migration، همزمانی محلی و آسیب‌دیدگی فایل |
| قرارداد API | REST + OpenAPI | قرارداد شفاف بین Flutter و Backend و امکان اتصال آتی | سازگاری نسخه‌ها، auth و contract tests |
| ذخیره فایل | abstraction مستقل؛ فایل محلی در On-prem و object storage سازگار با S3 در Hosted | عکس، نقشه، PDF و مدارک فنی | دسترسی مجاز، checksum، retention و backup |
| CI/CD | GitHub Actions | تست تکرارپذیر و artifact قابل ردیابی | عدم افشای secrets؛ pin کردن Actionها و مدیریت امضای انتشار |

### نسخه بسته‌های دیتابیس در شروع ماژول دارایی

برای API مبتنی بر .NET 10، EF Core 10.0.16 و Npgsql.EntityFrameworkCore.PostgreSQL 10.0.4 انتخاب شده‌اند. Provider نسخه 10.0.4 با EF Core 10 سازگار است و حداقل EF Core 10.0.15 را درخواست می‌کند. نسخه 10.0.16 این شرط را برآورده می‌کند. این نسخه‌ها در فایل csproj pin می‌شوند و تغییر آن‌ها باید با CI و بررسی سازگاری انجام شود.

منابع نسخه‌ها:
- https://www.nuget.org/packages/Microsoft.EntityFrameworkCore/10.0.16
- https://www.nuget.org/packages/Npgsql.EntityFrameworkCore.PostgreSQL/10.0.4

## ۳. چرا Flutter برای دو کلاینت؟

طبق صفحه رسمی پلتفرم‌های Flutter در زمان بررسی، Flutter 3.50 از Android و Windows 10/11 پشتیبانی می‌کند. این موضوع آن را گزینه مناسب برای Proof of Concept می‌کند؛ اما به معنی تأیید خودکار همه pluginهای مورد نیاز نیست.

مواردی که پیش از تثبیت باید روی یک نمونه کوچک آزمون شوند:
- چاپ مستقیم و انتخاب چاپگر در Windows.
- تولید PDF فارسی/RTL و فونت‌های مجاز.
- دوربین، QR/Barcode، انتخاب فایل و اعلان Android.
- بسته‌بندی و نصب Windows، auto-update و گزارش خرابی.
- پایگاه محلی و encryption.
- پایداری sync در اتصال ضعیف و قطع‌شونده.

اگر Flutter در تست چاپ حرفه‌ای، مدیریت فایل یا نیازهای Windows شکست مهمی نشان دهد، قبل از ساخت هسته محصول معماری کلاینت مجدداً ارزیابی می‌شود. هیچ تغییر فناوری بدون ADR و ارزیابی اثر انجام نمی‌شود.

## ۴. چرا .NET 10 LTS و PostgreSQL 18؟

در تاریخ بررسی، .NET 11 نسخه جدیدتر STS و .NET 10 نسخه LTS فعال است. این پروژه .NET 10 را برای چرخه پشتیبانی و ریسک کمتر انتخاب اولیه می‌کند؛ سیاست پشتیبانی رسمی .NET 10 تا ۱۴ نوامبر ۲۰۲۸ را نشان می‌دهد. به‌روزرسانی‌های امنیتی و patchهای جاری باید به‌طور منظم نصب شوند.

PostgreSQL 19 در نوامبر ۲۰۲۶ منتشر شده است؛ برای شروع پروژه، PostgreSQL 18 انتخاب محافظه‌کارانه‌تری است چون چرخه patch و پایداری بیشتری در محیط production طی می‌کند و طبق سیاست رسمی تا ۱۴ نوامبر ۲۰۳۰ پشتیبانی می‌شود. انتخاب major نسخه دیتابیس قبل از هر عرضه عمده بازبینی می‌شود.

## ۵. معماری Backend

شروع با Modular Monolith و مرزبندی دامنه:
- Identity & Tenancy
- Organization & Sites
- Asset Management
- Maintenance Planning
- Work Management
- Inspection & Measurement
- Overhaul & Shutdown
- Inventory & Procurement Integration
- Documents & Forms
- Reporting & Reliability
- Audit & Compliance
- Notifications & Synchronization

ماژول‌ها مالک داده و قواعد حوزه خود هستند؛ وابستگی متقاطع باید از طریق application service/contract انجام شود. API از EF Core و PostgreSQL استفاده می‌تواند بکند، اما مدل دامنه نباید به UI یا ساختار HTTP وابسته شود.

## ۶. معماری آفلاین و همگام‌سازی

- کلاینت فقط بخشی از داده موردنیاز نقش/سایت را cache می‌کند؛ همه دیتابیس سرور روی دستگاه کپی نمی‌شود.
- عملیات آفلاین در outbox محلی با شناسه idempotency یکتا ثبت می‌شوند.
- رویداد/فرمان sync وضعیت pending، sent، acknowledged، conflict و failed دارد.
- سرور درخواست تکراری را idempotent پردازش می‌کند.
- برای موجودیت‌های حساس version/ETag/optimistic concurrency به‌کار می‌رود.
- تعارض با سیاست دامنه حل می‌شود؛ آخرین نویسنده به‌صورت کورکورانه برنده نیست.
- برای تغییر همزمان فرم اجراشده یا تجهیز بحرانی، conflict به بررسی انسانی می‌رود.
- حذف داده تأییدشده با tombstone/رویداد و مجوز انجام می‌شود، نه حذف بی‌ردپا.
- نتیجه sync و زمان آخرین تأیید روی کلاینت قابل مشاهده باشد.

## ۷. تاریخ و واحدها

- زمان رخداد در سرور با UTC و نوع timestamp مناسب ذخیره می‌شود.
- timezone سایت در تنظیمات آن نگهداری می‌شود.
- تقویم شمسی یک لایه نمایش و ورود تاریخ است؛ تاریخ میلادی/UTC مرجع ذخیره‌سازی و تبادل خواهد بود.
- تبدیل تاریخ و قواعد سررسید شمسی با کتابخانه تست‌شده انجام شود.
- واحدهای اندازه‌گیری به‌صورت استاندارد و همراه با کمیت/واحد ذخیره شوند؛ تبدیل واحد history خام را حذف نکند.
- ریال/تومان باید با تنظیم صریح tenant مشخص شود؛ نمایش مبلغ بدون ذکر واحد ممنوع است.

## ۸. امنیت و مدل استقرار

- HTTPS/TLS برای ارتباط شبکه.
- هویت، نقش و مجوزهای ریزدانه در سطح tenant/site/module/action.
- اصل کمترین دسترسی و تفکیک وظایف.
- محافظت از داده آفلاین و token با قابلیت ذخیره امن سیستم‌عامل.
- audit trail، ثبت رخدادهای امنیتی، rate limiting و مدیریت نشست.
- مدیریت secret با environment/secret store؛ نه مخزن Git.
- backup رمزگذاری‌شده و آزمون restore.
- deployment On-prem با نصب و به‌روزرسانی کنترل‌شده؛ Hosted با جداسازی داده مشتریان.
- هیچ دسترسی مستقیم از اینترنت به پورت پایگاه داده ارائه نشود.

## ۹. تصمیم‌های باز

- انتخاب نسخه دقیق Flutter SDK و Dart با ثبت pin و lockfile.
- انتخاب package محلی (Drift/SQLite یا جایگزین) پس از تست encryption و sync.
- انتخاب لایه auth (ASP.NET Core Identity یا provider سازگار OIDC) پس از سناریوهای On-prem/Hosted.
- انتخاب موتور PDF و فونت با تست چاپ فارسی.
- انتخاب object store برای On-prem/Hosted.
- مدل چندمستاجری: schema جدا، database جدا یا tenant column + row-level protection.
- بسته‌بندی Windows: MSIX یا نصب‌کننده exe؛ بر اساس به‌روزرسانی و امضای ناشر.
- حداقل نسخه Android و Windows بر اساس نظرسنجی دستگاه‌های مشتریان هدف.

## ۱۰. منابع رسمی

- Flutter supported platforms: https://docs.flutter.dev/reference/supported-platforms
- .NET support policy: https://dotnet.microsoft.com/en-us/platform/support/policy
- PostgreSQL versioning policy: https://www.postgresql.org/support/versioning/
- SQLite: https://www.sqlite.org/docs.html
- MaintainX offline model as a market reference: https://help.getmaintainx.com/offline-mode
