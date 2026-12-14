# وضعیت اجرایی پروژه — فاز صفر و برش اول بانک تجهیزات

- تاریخ آخرین بازبینی: ۱۴ دسامبر ۲۰۲۶
- نسخه وضعیت: 0.3
- مخزن: https://github.com/davoodb1371/industrial-facilities-cmms
- شاخه اصلی: `main`
- شاخه توسعه بانک تجهیزات: `feature/asset-registry-core`

## ۱. هویت و استقلال مخزن

- [x] مخزن مستقل و Public ساخته شده است.
- [x] هیچ کد یا وابستگی از DABERIA یا DABERIA-Mobile-Connect وارد نشده است.
- [x] چهار قانون غیرقابل مذاکره محصول در منشور ثبت شده است.
- [x] مجوز متن‌باز به‌صورت خودکار اعطا نشده؛ انتخاب License به تصمیم مالک موکول است.

## ۲. مستندات مرجع و حافظه پروژه

- [x] منشور پروژه و نقشه راه مادر.
- [x] بنچمارک محصولات CMMS/EAM جهان.
- [x] طبقه‌بندی تجهیزات و کتابخانه اولیه فعالیت‌های نگهداری.
- [x] ماتریس اولیه ISO و الزامات قابل بررسی ایران.
- [x] تصمیم‌های معماری و دفتر تصمیم‌ها.
- [x] مدل مفهومی داده.
- [x] استاندارد فرم‌های قابل چاپ و مشخصات گزارش‌های مدیریتی/KPI.
- [x] مشخصات بانک تجهیزات و فیلدهای اختصاصی پویا.
- [x] راهبرد تست، امنیت، مشارکت و دفتر منابع.

## ۳. نمونه فنی Android و Windows

مسیر: `apps/client/`

- [x] پوسته Flutter با زبان پیش‌فرض فارسی و راست‌چین.
- [x] طراحی واکنش‌گرا برای اندازه موبایل و دسکتاپ.
- [x] widget test.
- [x] تولید runnerهای Android و Windows در CI.
- [x] اجرای موفق Dart format، Flutter analyze و widget tests در Product CI شماره ۲۱.

این نسخه هنوز پوسته اولیه رابط کاربری است؛ عملیات واقعی بانک تجهیزات در UI موبایل و Windows متصل نشده‌اند.

## ۴. Backend و بانک تجهیزات

مسیر: `backend/IndustrialFacilities.Api/`

- [x] ASP.NET Core روی .NET 10.
- [x] اتصال PostgreSQL با EF Core 10.0.16 و Npgsql EF provider 10.0.4.
- [x] Tenant و Site.
- [x] Asset Family و Asset Type.
- [x] Functional Location درختی.
- [x] Asset با Tag، سازنده، مدل، سریال، وضعیت و Criticality.
- [x] Specification Schema پویا برای ویژگی‌های اختصاصی هر Asset Type.
- [x] اعتبارسنجی نوع داده، فیلدهای اجباری و رد فیلدهای ناشناخته.
- [x] فیلتر Tenant/Site در Foreign Keyهای مرکب و مجوزهای API.
- [x] AuditEvent برای ایجاد و ویرایش داده‌های اصلی.
- [x] Version و optimistic concurrency برای ویرایش Asset.
- [x] SQL migration شماره 001 با history table.
- [x] تست‌های یکپارچه با PostgreSQL 18 واقعی.

**محدودیت‌های برش فعلی:** اتصال به صادرکننده JWT/OIDC واقعی باید با Authority/Audience مشتری پیکربندی شود؛ صدور توکن و مدیریت کاربران هنوز ماژول مستقل دارند. Import/Export تجهیزات، QR، ضمیمه‌ها، تاریخچه جابه‌جایی، روش امتیازدهی بحرانی‌بودن و UI عملیاتی در مراحل بعد هستند.

## ۵. نتیجه قطعی GitHub Actions

Product CI شماره ۱۸، روی commit `f0816853acaeec97c32ac31d62a68cc6376fe15b`: **موفق — ۵ از ۵ job**

| Job | نتیجه |
|---|---|
| Documentation integrity | موفق |
| .NET API build + PostgreSQL integration tests | موفق |
| Flutter format + analyze + widget tests | موفق |
| Android debug APK | موفق |
| Windows desktop build | موفق |

تست‌های API: **۸ موفق، صفر شکست، صفر skipped**. تست‌ها شامل دو endpoint پایه، رد کاربر بدون احراز هویت، جداسازی tenant، ثبت audit، اعتبارسنجی مشخصات پویا، جلوگیری از استفاده از نوع تجهیز tenant دیگر و optimistic concurrency هستند.

لینک اجرای موفق:
https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49231993066

Artifactهای همین commit:
- Android Debug APK: `if-cmms-android-debug` — Artifact ID `16726061802`.
- Windows x64 POC: `if-cmms-windows-x64-poc` — Artifact ID `16725399376`.
- تاریخ انقضای فعلی Artifactها: ۲۸ دسامبر ۲۰۲۶.

این فایل‌ها نمونه فنی هستند، نه انتشار تجاری یا نسخه عملیاتی نهایی. نصب روی گوشی واقعی و Windows مشتری، امضای انتشار، امنیت و تست پذیرش میدانی هنوز انجام نشده‌اند.

## ۶. خطاهای کشف‌شده و اصلاح‌شده در CI

در مسیر رسیدن به اجرای موفق، CI این موارد را کشف کرد و اصلاحات ثبت شد:
- آسیب‌پذیری High در Microsoft.Bcl.Cryptography 10.0.2؛ نسخه اصلاح‌شده 10.0.16 به‌صورت صریح pin شد و NuGet restore موفق شد.
- ناهماهنگی نسخه اسمبلی‌های EF Core Relational؛ بسته‌های EF Core و Relational روی 10.0.16 هم‌تراز شدند.
- تداخل نام Scheme در TestAuthenticationHandler و نبود import ILoggerFactory اصلاح شد.
- تفسیر ناخواسته آکولاد JSONB توسط ExecuteSqlRawAsync اصلاح شد؛ فایل SQL migration اکنون از DbCommand در همان transaction اجرا می‌شود.

## ۷. گام بعدی

برش اول بانک تجهیزات روی شاخه توسعه CI را گذرانده است. گام بعدی:
1. بازبینی Pull Request و ادغام کنترل‌شده به main.
2. تکمیل هویت و احراز هویت سازمانی با صادرکننده معتبر JWT/OIDC و مدیریت کاربران/نقش‌ها.
3. ساخت UI بانک تجهیزات در Flutter برای Android و Windows.
4. فرم ایجاد خانواده و نوع تجهیز با Specification Schema قابل تعریف توسط مدیر.
5. فرم شناسنامه دارایی، مکان عملکردی، درخت زیرتجهیز و جست‌وجو.
6. QR/Barcode، import Excel و گزارش خطای ورود گروهی.
7. سپس موتور Job Plan و برنامه‌ریزی تقویمی/کارکردی.

**قاعده:** هیچ مرحله‌ای با ظاهر صفحه یا موفقیت build به‌تنهایی تکمیل‌شده محسوب نمی‌شود؛ API، داده، مجوز، خطا، تاریخچه و تست باید همراه آن کامل باشند.

## ۸. مرحله بعدی — هویت و دسترسی چندمستاجری

در شاخه `feature/tenant-membership-access`، مدل TenantMembership/TenantMembershipRole و migration شماره ۰۰۲ افزوده شده است. Authorization API اکنون نقش واقعی عضویت را از PostgreSQL می‌خواند، نه از role claim توکن. آزمون‌های عدم عضویت، لغو عضویت، نقش Viewer و تفاوت نقش یک کاربر بین دو tenant اضافه شده‌اند.

صدور توکن OIDC و مدیریت حساب کاربری هنوز در این شاخه پیاده‌سازی نشده است. جهت فنی مصوب: ASP.NET Core Identity + OpenIddict stable 7.10.1، Authorization Code + PKCE S256، مرورگر خارجی و refresh-token rotation. این مرحله پیش از اتصال عملی UI به API تکمیل می‌شود.

## ۹. نتیجه مرحله هویت و دسترسی چندمستاجری

- شاخه: `feature/tenant-membership-access`
- commit کد و تست: `bf643dc4164d4bb7f80e254fc92de9cabcc28ad5`
- Product CI: شماره ۲۷، اجرا `49237337690`
- نتیجه: ۵ از ۵ job موفق.
- تست API: ۱۵ موفق، صفر شکست و صفر skipped روی PostgreSQL 18.
- Flutter format/analyze/widget tests موفق.
- Android debug APK ساخته شد: Artifact ID `16728285667`، نام `if-cmms-android-debug`.
- Windows x64 POC ساخته شد: Artifact ID `16726833670`، نام `if-cmms-windows-x64-poc`.
- تاریخ انقضای فعلی Artifactها: ۲۸ دسامبر ۲۰۲۶.

اجرای CI: https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49237337690

**آنچه اکنون پیاده‌سازی شده:** جداول TenantMembership و TenantMembershipRoles، migration شماره ۰۰۲، اعتبارسنجی عضویت فعال در هر درخواست API، بررسی نقش‌های tenant-scoped از PostgreSQL و رد دسترسی برای کاربر فاقد عضویت/عضویت لغوشده/نقش غیرمجاز. role claim توکن به‌تنهایی مجوز ایجاد یا ویرایش نمی‌دهد.

**آنچه هنوز پیاده‌سازی نشده:** ایجاد حساب کاربری، ورود OIDC، صدور access/refresh token، rotation/reuse detection، logout/revocation endpoint، invitation/bootstrap workflow، مدیریت کاربران و UI ورود Android/Windows. مشخصات طراحی در `docs/IDENTITY_ACCESS_SPEC_FA.md` است.

مرحله بعدی: پیاده‌سازی ASP.NET Core Identity + OpenIddict stable و ورود Authorization Code + PKCE S256 برای دو کلاینت، سپس مدیریت اعضا و نقش‌ها.
